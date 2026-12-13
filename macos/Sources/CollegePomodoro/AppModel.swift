import AppKit
import Combine
import ImageIO
import PomodoroCore
import SwiftUI
import UserNotifications

enum TimerMode: String, CaseIterable, Identifiable {
    case pomodoro, shortBreak, longBreak, stopwatch
    var id: String { rawValue }
    var label: String { ["Pomodoro", "Short Break", "Long Break", "Stopwatch"][TimerMode.allCases.firstIndex(of: self)!] }
    var sessionMode: SessionMode { self == .shortBreak ? .shortBreak : self == .longBreak ? .longBreak : .pomodoro }
}

enum TimerStatus { case idle, running, paused }

struct CustomBackground: Identifiable, Hashable {
    let id: String // "custom:<uuid>"
    let url: URL
    let seed: RGB
}

@MainActor
final class AppModel: ObservableObject {
    let store: Store
    let sync: SyncService
    let cloud: CloudSync
    let audio = AudioEngine()
    let updater = Updater()

    @Published var lib = Library()
    @Published var selection = "calendar"
    @Published var search = ""
    @Published var showSettings = false
    @Published var settingsTab = "general"
    @Published var showProfile = false
    @Published var showImport = false
    /// Keeps the start screen up while the later steps run, after the name is already saved.
    @Published var onboardingActive = false
    /// Bumped when sync status changes. Kept in its own small object so only the sync views redraw
    /// (publishing on the model would re-render the whole window every 15 s).
    let syncTicker = SyncTicker()
    var syncTick: Int { get { syncTicker.tick } set { syncTicker.tick = newValue } }
    @Published var banner: String?
    @Published var systemDark = true
    @Published var customBackgrounds: [CustomBackground] = []

    // Timer
    @Published var timerMode: TimerMode = .pomodoro
    @Published var status: TimerStatus = .idle
    /// Focus mode (the Focus screen's Fullscreen button): side panels hidden, bigger clock, same window.
    @Published var focusMode = false {
        didSet { if focusMode && selection != "focus" { focusMode = false } }
    }
    /// The countdown changes every second; it is NOT published on the model (that would redraw the whole
    /// app each second and close open menus). Timer displays watch `clock` instead, via `Ticking { }`.
    let clock = TimerClock()
    var remaining = 25 * 60 { didSet { if remaining != oldValue { clock.beat &+= 1 } } }
    var elapsed = 0 { didSet { if elapsed != oldValue { clock.beat &+= 1 } } }
    @Published var activeTaskId: String?
    var now = Date()
    private var endDate: Date?
    private var sessionStart: Date?
    private var segmentStart: Date?
    private var focusedSeconds = 0
    private var cycleCount = 0
    private var ticker: AnyCancellable?
    private var schemeCache: [String: M3.Scheme] = [:]
    /// The custom photo on screen, decoded at the screen's size (not the file's), one at a time.
    private var photoCache: (id: String, image: CGImage)?
    /// Background picker thumbnails: drawn off the main thread when shown, dropped when the picker closes.
    let thumbnails = Thumbnails()

    var settings: StudySettings { lib.settings }

    init() {
        let store: Store
        do { store = try Store(url: Store.defaultURL) } catch {
            fatalError("Cannot open the local database: \(error)")
        }
        self.store = store
        store.removeItemsOfDeletedCourses()
        let wifi = SyncService(store: store)
        self.sync = wifi
        self.cloud = CloudSync(store: store, platform: "macos", deviceName: { wifi.deviceName })
        sync.onEvent = { [weak self] e in
            Task { @MainActor in self?.handle(e) }
        }
        cloud.onEvent = { [weak self] e in
            Task { @MainActor in self?.handle(e) }
        }
        reload()
        loadCustomBackgrounds()
        remaining = plannedSeconds(.pomodoro)
        sync.start()
        cloud.start()
        ticker = Timer.publish(every: 0.25, on: .main, in: .common).autoconnect().sink { [weak self] d in self?.tick(d) }
        if Bundle.main.bundleIdentifier != nil {
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        }
        audio.setNoise("none", volume: 0)
        Task { [weak self] in
            await self?.updater.check(manual: false) { msg in self?.banner = msg }
        }
    }

    private func handle(_ e: SyncEvent) {
        switch e {
        case .dataChanged: reload()
        case .statusChanged: syncTick += 1
        case .paired(let name): banner = "Paired with \(name). Syncing now…"; syncTick += 1
        case .pairingFailed(let m): banner = m; syncTick += 1
        }
    }

    func reload() {
        let old = lib.settings
        lib = Library(store: store)
        if status == .idle, old.pomodoroMinutes != lib.settings.pomodoroMinutes || old.shortBreakMinutes != lib.settings.shortBreakMinutes
            || old.longBreakMinutes != lib.settings.longBreakMinutes {
            remaining = plannedSeconds(timerMode)
        }
        if status == .running, old.whiteNoise != lib.settings.whiteNoise || old.whiteNoiseVolume != lib.settings.whiteNoiseVolume {
            applyNoise()
        }
    }

    /// Every write goes through here: store (+outbox), refresh UI, schedule a sync.
    func save<T: RecordModel>(_ m: T) { store.save(m); afterWrite() }
    func delete<T: RecordModel>(_ m: T) { store.delete(T.table, m.id); afterWrite() }
    func afterWrite() { reload(); sync.markDirty(); cloud.markDirty() }

    func updateSettings(_ f: (inout StudySettings) -> Void) {
        var s = lib.settings
        f(&s)
        save(s)
    }

    // MARK: - Study data actions

    func addTask(title: String, type: StudyType, pomodoros: Int, courseId: String?, due: String?, someday: Bool = false, priority: Priority = .none) {
        let t = title.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        let orders = lib.tasks.map(\.sortOrder)
        let order = settings.addNewTasksOnTop ? (orders.min() ?? 0) - 1 : (orders.max() ?? 0) + 1
        save(StudyTask(courseId: courseId, title: t, type: type, priority: priority, estimatedPomodoros: max(1, pomodoros),
                       dueDate: due, isSomeday: someday, sortOrder: order))
    }

    /// Task rows showing their subtask checklist.
    @Published var expandedTasks: Set<String> = []

    func toggleSubtask(_ t: StudyTask, _ subId: String) {
        var t = t
        guard let i = t.subtasks.firstIndex(where: { $0.id == subId }) else { return }
        t.subtasks[i].done.toggle()
        if t.subtasks[i].done && settings.playCompletionSound { audio.playChime("soft_chime", volume: Float(settings.alarmVolume) * 0.6) }
        save(t)
    }

    /// Moves a course into another semester folder (drag and drop in the sidebar).
    func moveCourse(_ courseId: String, to semesterId: String) {
        guard var c = lib.courses.first(where: { $0.id == courseId }), c.semesterId != semesterId else { return }
        c.semesterId = semesterId
        c.sortOrder = (lib.courses.filter { $0.semesterId == semesterId }.map(\.sortOrder).max() ?? 0) + 1
        save(c)
        if var s = lib.semesters.first(where: { $0.id == semesterId }), !s.isExpanded { s.isExpanded = true; save(s) }
    }

    func toggleComplete(_ t: StudyTask) {
        var t = t
        t.isCompleted.toggle()
        t.completedAt = t.isCompleted ? DateUtil.nowMs() : nil
        if t.isCompleted && settings.playCompletionSound { audio.playChime("soft_chime", volume: Float(settings.alarmVolume)) }
        if t.isCompleted && activeTaskId == t.id && status == .idle { activeTaskId = nil }
        save(t)
    }

    func addSemester(_ name: String) {
        let n = name.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { return }
        save(Semester(name: n, sortOrder: (lib.semesters.map(\.sortOrder).max() ?? 0) + 1))
    }

    func addCourse(_ name: String, semesterId: String, color: String) {
        let n = name.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { return }
        save(Course(semesterId: semesterId, name: n, colorHex: color, sortOrder: (lib.courses.map(\.sortOrder).max() ?? 0) + 1))
    }

    func deleteCourse(_ c: Course) {
        // A course's items go with it, so nothing is left behind on the calendar.
        for t in lib.tasks where t.courseId == c.id { store.delete(StudyTask.table, t.id) }
        if let a = activeTaskId, lib.task(a)?.courseId == c.id, status == .idle { activeTaskId = nil }
        delete(c)
        if selection == "course:\(c.id)" { selection = "today" }
    }

    func deleteSemester(_ s: Semester) {
        for c in lib.courses where c.semesterId == s.id { deleteCourse(c) }
        delete(s)
    }

    /// Imports a syllabus JSON produced by an AI from the prompt in Import → Copy AI prompt.
    func importSyllabus(_ text: String) throws -> SyllabusImport.Summary {
        let v = try SyllabusImport.parse(text)
        let sum = SyllabusImport.apply(v, to: store)
        afterWrite()
        return sum
    }

    func updateProfile(_ f: (inout Profile) -> Void) {
        var p = lib.profile
        f(&p)
        save(p)
    }

    // MARK: - Theme

    var isDark: Bool {
        switch settings.themeMode { case "light": return false; case "dark": return true; default: return systemDark }
    }

    func seed(forBackground id: String) -> RGB {
        if let c = customBackgrounds.first(where: { $0.id == id }) { return c.seed }
        return RGB(hex: SceneLibrary.scene(id)?.seed ?? "#6E98A3") ?? RGB(110, 152, 163)
    }

    var backgroundId: String {
        let id = settings.selectedBackgroundId
        if SceneLibrary.scene(id) != nil || customBackgrounds.contains(where: { $0.id == id }) { return id }
        return "misty_lake"
    }

    var presetSeed: RGB? {
        SceneLibrary.presets.first { $0.id == settings.colorSource }.flatMap { RGB(hex: $0.seed) }
    }

    /// Colours for the timer screen: background-derived when "Match Timer Background".
    /// Profile & Sync: always a dark scheme built from the current background, so the sheet's tint and
    /// accent follow the scene (and its text stays readable).
    var sheetColors: Palette {
        let seed = seed(forBackground: backgroundId)
        let key = "sheet-\(seed.hex)"
        if let s = schemeCache[key] { return Palette(s) }
        let s = M3.scheme(seed: seed, dark: true)
        schemeCache[key] = s
        return Palette(s)
    }

    var timerColors: Palette { palette(seed: presetSeed ?? seed(forBackground: backgroundId)) }

    /// Colours for every other screen: same as the timer when global sync is on.
    var colors: Palette {
        if settings.syncThemeGlobally { return timerColors }
        return palette(seed: presetSeed ?? RGB(hex: "#5B9EA0")!)
    }

    private func palette(seed: RGB) -> Palette {
        let key = "\(seed.hex)-\(isDark)"
        if let s = schemeCache[key] { return Palette(s) }
        let s = M3.scheme(seed: seed, dark: isDark)
        schemeCache[key] = s
        return Palette(s)
    }

    /// A custom photo background (nil for the built-in scenes, which the backdrop draws itself).
    func customBackground(_ id: String) -> CGImage? {
        guard SceneLibrary.scene(id) == nil, let c = customBackgrounds.first(where: { $0.id == id }) else { return nil }
        if let p = photoCache, p.id == id { return p.image }
        let screen = NSScreen.screens.map { max($0.frame.width, $0.frame.height) * $0.backingScaleFactor }.max() ?? 2880
        let img = downsampledImage(c.url, maxPixel: Int(screen))
        photoCache = img.map { (id, $0) }
        return img
    }

    // MARK: - Custom backgrounds (kept on this Mac; not synced)

    var backgroundsDir: URL { Store.defaultURL.deletingLastPathComponent().appendingPathComponent("Backgrounds") }

    func loadCustomBackgrounds() {
        let files = (try? FileManager.default.contentsOfDirectory(at: backgroundsDir, includingPropertiesForKeys: nil)) ?? []
        customBackgrounds = files.filter { ["jpg", "jpeg", "png"].contains($0.pathExtension.lowercased()) }.sorted { $0.path < $1.path }.compactMap { url in
            // A small decode is all the colour seed needs (not the whole photo).
            guard let img = downsampledImage(url, maxPixel: 128) else { return nil }
            return CustomBackground(id: "custom:\(url.deletingPathExtension().lastPathComponent)", url: url,
                                    seed: SceneLibrary.seed(of: img, fallback: RGB(110, 152, 163)))
        }
    }

    func addCustomBackground() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.jpeg, .png, .webP, .heic]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url, let img = NSImage(contentsOf: url),
              let jpeg = resizedJPEG(img, maxSide: 2400, quality: 0.88) else { return }
        try? FileManager.default.createDirectory(at: backgroundsDir, withIntermediateDirectories: true)
        let id = UUID().uuidString.lowercased()
        let dest = backgroundsDir.appendingPathComponent("\(id).jpg")
        try? jpeg.write(to: dest)
        loadCustomBackgrounds()
        updateSettings { $0.selectedBackgroundId = "custom:\(id)" }
    }

    func removeCustomBackground(_ c: CustomBackground) {
        try? FileManager.default.removeItem(at: c.url)
        if photoCache?.id == c.id { photoCache = nil }
        thumbnails.forget(c.id)
        loadCustomBackgrounds()
        if settings.selectedBackgroundId == c.id { updateSettings { $0.selectedBackgroundId = "misty_lake" } }
    }

    func rotateBackground() {
        let ids = SceneLibrary.scenes.map(\.id) + customBackgrounds.map(\.id)
        let choices = ids.filter { $0 != backgroundId }
        if let next = choices.randomElement() { updateSettings { $0.selectedBackgroundId = next } }
    }

    // MARK: - Timer

    func plannedSeconds(_ m: TimerMode) -> Int {
        switch m {
        case .pomodoro: return settings.pomodoroMinutes * 60
        case .shortBreak: return settings.shortBreakMinutes * 60
        case .longBreak: return settings.longBreakMinutes * 60
        case .stopwatch: return 0
        }
    }

    var displaySeconds: Int { timerMode == .stopwatch ? elapsed : remaining }
    var progress: Double {
        if timerMode == .stopwatch { return Double(elapsed % 3600) / 3600 }
        let total = max(plannedSeconds(timerMode), 1)
        return 1 - Double(remaining) / Double(total)
    }

    func setMode(_ m: TimerMode) {
        guard status == .idle else { return }
        timerMode = m
        remaining = plannedSeconds(m)
        elapsed = 0
    }

    func focus(on task: StudyTask, start: Bool = true) {
        activeTaskId = task.id
        if start, status == .idle {
            if timerMode != .pomodoro && timerMode != .stopwatch { setMode(.pomodoro) }
            startTimer()
        }
    }

    func startTimer() {
        switch status {
        case .idle:
            if timerMode == .pomodoro && settings.rotateBackgroundEverySession { rotateBackground() }
            sessionStart = Date()
            focusedSeconds = 0
            if timerMode == .stopwatch { elapsed = 0 } else { remaining = plannedSeconds(timerMode) }
        case .paused: break
        case .running: return
        }
        segmentStart = Date()
        if timerMode != .stopwatch { endDate = Date().addingTimeInterval(TimeInterval(remaining)) }
        status = .running
        applyNoise()
    }

    func pauseTimer() {
        guard status == .running else { return }
        accumulate()
        if let e = endDate { remaining = max(0, Int(e.timeIntervalSinceNow.rounded(.up))) }
        endDate = nil
        status = .paused
        audio.setNoise("none", volume: 0)
    }

    func toggleTimer() { status == .running ? pauseTimer() : startTimer() }

    /// Finish now and log the time actually focused.
    func completeTimer() {
        guard status != .idle else { return }
        if status == .running { accumulate() }
        finish(early: true)
    }

    func resetTimer() {
        status = .idle
        endDate = nil
        remaining = plannedSeconds(timerMode)
        elapsed = 0
        audio.setNoise("none", volume: 0)
    }

    private func accumulate() {
        if let s = segmentStart { focusedSeconds += Int(Date().timeIntervalSince(s).rounded()) }
        segmentStart = nil
    }

    private func applyNoise() {
        let on = status == .running && timerMode != .shortBreak && timerMode != .longBreak
        audio.setNoise(on ? settings.whiteNoise : "none", volume: Float(settings.whiteNoiseVolume))
    }

    private func tick(_ d: Date) {
        now = d
        guard status == .running else { return }
        if timerMode == .stopwatch {
            elapsed = focusedSeconds + Int(Date().timeIntervalSince(segmentStart ?? Date()))
            return
        }
        guard let e = endDate else { return }
        remaining = max(0, Int(e.timeIntervalSinceNow.rounded(.up)))
        if remaining <= 0 { accumulate(); finish(early: false) }
    }

    private func finish(early: Bool) {
        let mode = timerMode
        let duration = early || mode == .stopwatch ? focusedSeconds : plannedSeconds(mode)
        let task = lib.task(activeTaskId)
        if duration >= 30 {
            store.save(FocusSession(taskId: task?.id, courseId: task?.courseId, mode: mode.sessionMode, durationSeconds: duration,
                                    startedAt: Int64((sessionStart ?? Date()).timeIntervalSince1970 * 1000), endedAt: DateUtil.nowMs(),
                                    backgroundId: backgroundId))
        }
        if mode == .pomodoro, !early || duration >= plannedSeconds(.pomodoro) / 2, var t = task {
            t.completedPomodoros += 1
            store.save(t)
        }
        afterWrite()
        status = .idle
        endDate = nil
        audio.setNoise("none", volume: 0)
        if settings.alarmSound != "none" { audio.playChime(settings.alarmSound, volume: Float(settings.alarmVolume)) }

        var next: TimerMode = .pomodoro
        var auto = false
        switch mode {
        case .pomodoro:
            cycleCount += 1
            if settings.disableBreak { next = .pomodoro; auto = settings.autoStartNextPomodoro }
            else {
                next = cycleCount % max(settings.longBreakAfter, 1) == 0 ? .longBreak : .shortBreak
                auto = settings.autoStartBreak
            }
            notify("Pomodoro complete", task.map { "\($0.title) — time for a break." } ?? "Time for a break.")
        case .shortBreak, .longBreak:
            next = .pomodoro; auto = settings.autoStartNextPomodoro
            notify("Break over", "Ready for the next focus session?")
        case .stopwatch:
            next = .stopwatch
            notify("Focus logged", "\(Fmt.minutes(duration / 60)) recorded.")
        }
        timerMode = next
        remaining = plannedSeconds(next)
        elapsed = 0
        if auto { startTimer() }
    }

    private func notify(_ title: String, _ body: String) {
        guard Bundle.main.bundleIdentifier != nil else { return }
        let c = UNMutableNotificationContent()
        c.title = title; c.body = body
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: nil))
    }

    var menuBarTitle: String {
        status == .idle ? "" : "\(status == .paused ? "⏸ " : "")\(Fmt.clock(displaySeconds))"
    }

    // MARK: - Backup

    func exportBackup() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "College Pomodoro Backup \(DateUtil.dayString(Date())).json"
        panel.allowedContentTypes = [.json]
        if panel.runModal() == .OK, let url = panel.url {
            do { try store.exportJSON().write(to: url); banner = "Backup saved to \(url.lastPathComponent)." } catch { banner = "Backup failed: \(error.localizedDescription)" }
        }
    }
}

/// Decodes an image file straight to at most `maxPixel` on its long side (ImageIO thumbnailing:
/// the full-size bitmap is never held in memory).
func downsampledImage(_ url: URL, maxPixel: Int) -> CGImage? {
    guard let src = CGImageSourceCreateWithURL(url as CFURL, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
    let opts: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                                 kCGImageSourceShouldCacheImmediately: true, kCGImageSourceThumbnailMaxPixelSize: maxPixel]
    return CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary)
}

/// Background picker thumbnails. Each is drawn on a background thread the first time the picker shows
/// it; all of them are released when the picker closes, so 40 scenes never sit in memory for nothing.
@MainActor final class Thumbnails: ObservableObject {
    @Published private(set) var images: [String: CGImage] = [:]
    private var pending: Set<String> = []
    private var generation = 0

    func image(_ id: String, photo: URL?) -> CGImage? {
        if let i = images[id] { return i }
        guard !pending.contains(id) else { return nil }
        pending.insert(id)
        let gen = generation
        Task.detached(priority: .utility) {
            let img: CGImage?
            if let photo { img = downsampledImage(photo, maxPixel: 400) }
            else if let s = SceneLibrary.scene(id) { img = SceneLibrary.render(s, width: 320, height: 200) }
            else { img = nil }
            await MainActor.run { [weak self] in
                guard let self, gen == self.generation else { return }
                self.pending.remove(id)
                if let img { self.images[id] = img }
            }
        }
        return nil
    }

    func forget(_ id: String) { images[id] = nil; pending.remove(id) }

    func release() {
        generation += 1
        pending = []
        if !images.isEmpty { images = [:] }
    }
}

func resizedJPEG(_ img: NSImage, maxSide: CGFloat, quality: CGFloat) -> Data? {
    guard let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
    let scale = min(1, maxSide / CGFloat(max(cg.width, cg.height)))
    let w = Int(CGFloat(cg.width) * scale), h = Int(CGFloat(cg.height) * scale)
    guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                              bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
    ctx.interpolationQuality = .high
    ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
    guard let out = ctx.makeImage() else { return nil }
    return NSBitmapImageRep(cgImage: out).representation(using: .jpeg, properties: [.compressionFactor: quality])
}


final class SyncTicker: ObservableObject {
    @Published var tick = 0
}

/// Beats once per second while a timer runs; only timer displays observe it.
final class TimerClock: ObservableObject {
    @Published var beat = 0
}

/// Redraws its content on every timer beat, without redrawing the rest of the app.
struct Ticking<Content: View>: View {
    @EnvironmentObject var model: AppModel
    @ViewBuilder let content: () -> Content
    var body: some View { TickingInner(clock: model.clock, content: content) }
}

private struct TickingInner<Content: View>: View {
    @ObservedObject var clock: TimerClock
    let content: () -> Content
    var body: some View { content() }
}
