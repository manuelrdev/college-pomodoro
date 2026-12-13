import Network
import PomodoroCore
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.md) var md
    @Environment(\.dismiss) var dismiss
    let tabs = [("general", "General", "gearshape"), ("timer", "Pomodoro Timer", "timer"),
                ("projects", "Projects", "folder"), ("appearance", "Appearance & Theme", "paintpalette"), ("about", "About", "info.circle")]

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Settings").font(.system(size: 20, weight: .semibold)).padding(.horizontal, 12).padding(.bottom, 12)
                ForEach(tabs, id: \.0) { t in
                    let on = model.settingsTab == t.0
                    Button { model.settingsTab = t.0 } label: {
                        Label(t.1, systemImage: t.2).font(.system(size: 13, weight: on ? .semibold : .regular))
                            .foregroundStyle(on ? md.onSecondaryContainer : md.onSurface)
                            .padding(.horizontal, 14).frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                            .background(on ? md.secondaryContainer : .clear, in: Capsule()).contentShape(Capsule())
                    }.buttonStyle(.plain)
                }
                Spacer()
            }
            .padding(16).frame(width: 230).background(md.surfaceLow)
            VStack(spacing: 0) {
                HStack { Spacer(); IconButton(icon: "xmark", label: "Close settings") { dismiss() } }.padding(12)
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        switch model.settingsTab {
                        case "timer": TimerTab()
                        case "projects": ProjectsTab()
                        case "appearance": AppearanceTab()
                        case "about": AboutTab()
                        default: GeneralTab()
                        }
                    }
                    .padding(.horizontal, 28).padding(.bottom, 28)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .background(md.surfaceHigh)
        }
        .foregroundStyle(md.onSurface)
        .frame(width: 900, height: 640)
    }
}

struct Section2<Content: View>: View {
    @Environment(\.md) var md
    let title: String
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(md.primary)
            VStack(alignment: .leading, spacing: 0) { content }
                .padding(.horizontal, 16).padding(.vertical, 8)
                .background(md.surface, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        }
    }
}

func settingBinding<T>(_ model: AppModel, _ kp: WritableKeyPath<StudySettings, T>) -> Binding<T> {
    Binding(get: { model.settings[keyPath: kp] }, set: { v in model.updateSettings { $0[keyPath: kp] = v } })
}

// MARK: General

struct GeneralTab: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        Section2(title: "Behavior") {
            ToggleRow(title: "Play task completion sound", isOn: settingBinding(model, \.playCompletionSound))
            Divider()
            ToggleRow(title: "Add new tasks on top", isOn: settingBinding(model, \.addNewTasksOnTop))
        }
        Section2(title: "Optional Features") {
            ToggleRow(title: "Focus Time Ranking", subtitle: "Adds a 7‑day course ranking to the focus status panel.", isOn: settingBinding(model, \.enableFocusRanking))
            Divider()
            ToggleRow(title: "Forest", subtitle: "Grows a tree in the status panel for each Pomodoro today.", isOn: settingBinding(model, \.enableForest))
            Divider()
            ToggleRow(title: "Group", subtitle: "Reserved — no group features yet (nothing is shared with other people).", isOn: settingBinding(model, \.enableGroup))
        }
        Section2(title: "Account & Sync") {
            HStack {
                Text("Your profile, account and pairing with your other computer are under your name at the top of the sidebar.")
                    .font(.caption).fixedSize(horizontal: false, vertical: true)
                Spacer()
                PillButton(title: "Open Profile", kind: .tonal) { model.showSettings = false; model.showProfile = true }
            }.padding(.vertical, 8)
        }
    }
}

struct SyncSection: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var syncTicker: SyncTicker
    @Environment(\.md) var md
    var initialMode: String? = nil
    /// Inside the Profile & Sync sheet: no section title, the status row is shown by the sheet itself.
    var compact = false
    @State private var mode: String? // "host" | "join"
    @State private var code = ""
    @State private var manual = ""
    @State private var selected: String?
    @State private var joining = false
    @State private var joinError: String?
    @State private var deviceName = ""

    var body: some View {
        let _ = syncTicker.tick
        if compact {
            VStack(alignment: .leading, spacing: 0) { rows(statusRow: true) }
        } else {
            Section2(title: "Sync with your Windows PC (Wi‑Fi)") { rows(statusRow: true) }
        }
    }

    @ViewBuilder func rows(statusRow: Bool) -> some View {
            HStack {
                Circle().fill(model.sync.isOnline ? Color.green : md.outline).frame(width: 8, height: 8)
                Text(model.sync.peers.isEmpty ? "Not paired yet" : (model.sync.isOnline ? "Online" : "Paired device not reachable"))
                Text("·").foregroundStyle(md.onSurfaceVariant)
                Text("Last synced: \(model.sync.lastSynced.map(Fmt.relative) ?? "never")").foregroundStyle(md.onSurfaceVariant)
                Spacer()
                PillButton(title: "Sync Now", icon: "arrow.triangle.2.circlepath", kind: .tonal) { Task { await model.sync.syncAll() } }
            }.padding(.vertical, 8)
            if let e = model.sync.lastError, !model.sync.peers.isEmpty {
                Text(e).font(.caption).foregroundStyle(md.error).padding(.bottom, 6)
            }
            Divider()
            HStack {
                Text("This computer's name")
                Spacer()
                TextField("Name", text: $deviceName).textFieldStyle(.roundedBorder).frame(width: 220)
                    .onSubmit { model.sync.deviceName = deviceName }
            }.padding(.vertical, 8)
            Divider()
            ForEach(model.sync.peers, id: \.deviceId) { p in
                HStack {
                    Image(systemName: p.platform == "windows" ? "pc" : "laptopcomputer")
                    VStack(alignment: .leading) {
                        Text(p.name)
                        Text("\(p.platform == "windows" ? "Windows" : "Mac") · last synced \(p.lastSynced.map(Fmt.relative) ?? "never")").font(.caption).foregroundStyle(md.onSurfaceVariant)
                    }
                    Spacer()
                    PillButton(title: "Unpair", kind: .text) { model.sync.unpair(p.deviceId) }
                }.padding(.vertical, 6)
                Divider()
            }
            HStack {
                PillButton(title: "Pair a device", icon: "qrcode", kind: mode == "host" ? .filled : .tonal) {
                    code = model.sync.openPairing(); mode = "host"
                }
                PillButton(title: "Join with code", icon: "keyboard", kind: mode == "join" ? .filled : .tonal) {
                    model.sync.closePairing(); mode = "join"; joinError = nil
                }
                Spacer()
            }.padding(.vertical, 10)
            if mode == "host" { hostPanel }
            if mode == "join" { joinPanel }
            Color.clear.frame(height: 0)
        .onAppear {
            deviceName = model.sync.deviceName
            if mode == nil, let m = initialMode {
                if m == "host" { code = model.sync.openPairing() }
                mode = m
            }
        }
        .onDisappear { model.sync.closePairing() }
    }

    var hostPanel: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            VStack(alignment: .leading, spacing: 8) {
                if let p = model.sync.pairingCode {
                    Text("On your other computer click your name in the sidebar → Join with code, choose “\(model.sync.deviceName)” and type:")
                        .font(.callout).fixedSize(horizontal: false, vertical: true)
                    Text(p.code).font(.system(size: 34, weight: .bold, design: .monospaced)).foregroundStyle(md.primary).textSelection(.enabled)
                    Text("Code expires in \(p.secondsLeft / 60):\(String(format: "%02d", p.secondsLeft % 60)). One wrong attempt cancels it.")
                        .font(.caption).foregroundStyle(md.onSurfaceVariant)
                    Text("If this Mac isn't listed there, enter its address manually: \(localAddresses().map { "\($0):\(model.sync.port)" }.joined(separator: "  or  "))")
                        .font(.caption).foregroundStyle(md.onSurfaceVariant).textSelection(.enabled)
                } else {
                    Text("Pairing closed.").foregroundStyle(md.onSurfaceVariant)
                    PillButton(title: "New code", kind: .tonal) { code = model.sync.openPairing() }
                }
            }
            .padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(md.surfaceHigh, in: RoundedRectangle(cornerRadius: Radius.row))
            .padding(.bottom, 10)
        }
    }

    var joinPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("1. On the other computer press “Pair a device”. 2. Choose it below. 3. Type the code it shows.").font(.callout)
            let found = model.sync.discovered
            if found.isEmpty { Text("Looking for computers on this network…").font(.caption).foregroundStyle(md.onSurfaceVariant) }
            ForEach(found) { d in
                Button { selected = d.id; manual = "" } label: {
                    HStack {
                        Image(systemName: selected == d.id ? "largecircle.fill.circle" : "circle").foregroundStyle(md.primary)
                        Text(d.name)
                        Spacer()
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            HStack {
                Text("Or address")
                TextField("192.168.1.20:47821", text: $manual).textFieldStyle(.roundedBorder).frame(width: 200)
                    .onChange(of: manual) { _, v in if !v.isEmpty { selected = nil } }
            }
            HStack {
                Text("Code")
                TextField("XXXX-XXXX", text: $code).textFieldStyle(.roundedBorder).font(.system(.body, design: .monospaced)).frame(width: 140)
                PillButton(title: joining ? "Pairing…" : "Pair") { join() }.disabled(joining)
            }
            if let joinError { Text(joinError).font(.caption).foregroundStyle(md.error).fixedSize(horizontal: false, vertical: true) }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(md.surfaceHigh, in: RoundedRectangle(cornerRadius: Radius.row))
        .padding(.bottom, 10)
    }

    func join() {
        joinError = nil
        let endpoint: NWEndpoint?
        if let s = selected, let d = model.sync.discovered.first(where: { $0.id == s }) {
            endpoint = d.endpoint
        } else {
            let parts = manual.split(separator: ":")
            let port = parts.count > 1 ? UInt16(parts[1]) : SyncService.defaultPort
            endpoint = parts.first.flatMap { h in port.flatMap { NWEndpoint.Port(rawValue: $0) }.map { NWEndpoint.hostPort(host: NWEndpoint.Host(String(h)), port: $0) } }
        }
        guard let endpoint else { joinError = "Choose a computer or type its address."; return }
        joining = true
        Task {
            do {
                let name = try await model.sync.join(endpoint: endpoint, code: code)
                model.banner = "Paired with \(name)."
                mode = nil; code = ""
            } catch { joinError = error.localizedDescription }
            joining = false
        }
    }
}

func localAddresses() -> [String] {
    var out: [String] = []
    var ifaddr: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&ifaddr) == 0 else { return [] }
    defer { freeifaddrs(ifaddr) }
    var p = ifaddr
    while let a = p {
        let flags = Int32(a.pointee.ifa_flags)
        if let sa = a.pointee.ifa_addr, sa.pointee.sa_family == UInt8(AF_INET), flags & IFF_LOOPBACK == 0, flags & IFF_UP != 0 {
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(sa, socklen_t(sa.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                out.append(String(cString: host))
            }
        }
        p = a.pointee.ifa_next
    }
    return out
}

// MARK: Pomodoro Timer

struct TimerTab: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        Section2(title: "Durations") {
            pickerRow("Pomodoro Length", \.pomodoroMinutes, Array(15...90), "Minutes")
            Divider()
            pickerRow("Short Break Length", \.shortBreakMinutes, Array(1...30), "Minutes")
            Divider()
            pickerRow("Long Break Length", \.longBreakMinutes, Array(5...60), "Minutes")
            Divider()
            pickerRow("Long Break After", \.longBreakAfter, Array(2...8), "Pomodoros")
        }
        Section2(title: "Automation") {
            ToggleRow(title: "Auto Start of Next Pomodoro", isOn: settingBinding(model, \.autoStartNextPomodoro))
            Divider()
            ToggleRow(title: "Auto Start of Break", isOn: settingBinding(model, \.autoStartBreak))
            Divider()
            ToggleRow(title: "Disable Break", isOn: settingBinding(model, \.disableBreak))
        }
        Section2(title: "Audio") {
            HStack {
                Text("Alarm Sound")
                Spacer()
                Picker("", selection: settingBinding(model, \.alarmSound)) {
                    ForEach(AudioCatalog.alarms, id: \.0) { Text($0.1).tag($0.0) }
                }.labelsHidden().frame(width: 180)
                IconButton(icon: "play.circle", label: "Preview alarm") { model.audio.playChime(model.settings.alarmSound, volume: Float(model.settings.alarmVolume)) }
            }.padding(.vertical, 6)
            Divider()
            HStack {
                Text("Volume")
                Spacer()
                Slider(value: settingBinding(model, \.alarmVolume), in: 0...1).frame(width: 240)
            }.padding(.vertical, 6)
        }
    }

    func pickerRow(_ title: String, _ kp: WritableKeyPath<StudySettings, Int>, _ values: [Int], _ unit: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Picker("", selection: settingBinding(model, kp)) {
                ForEach(values, id: \.self) { Text("\($0) \(unit)").tag($0) }
            }.labelsHidden().frame(width: 180)
        }.padding(.vertical, 6)
    }
}

// MARK: Projects

struct ProjectsTab: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.md) var md
    var body: some View {
        Section2(title: "Smart Lists") {
            let keys = ["overdue", "tomorrow", "this_week", "next_7_days", "high_priority", "medium_priority", "low_priority", "planned", "all", "someday", "events", "completed"]
            ForEach(keys, id: \.self) { k in
                ToggleRow(title: smartLists.first { $0.key == k }!.title, isOn: Binding(
                    get: { model.settings.listVisible(k) },
                    set: { v in model.updateSettings { $0.visibleSmartLists[k] = v } }))
                if k != keys.last { Divider() }
            }
        }
        Section2(title: "Semesters & Courses") {
            if model.lib.semesters.isEmpty { Text("No semesters yet — use “New Folder” in the sidebar.").foregroundStyle(md.onSurfaceVariant).padding(.vertical, 8) }
            ForEach(model.lib.semesters) { s in
                HStack {
                    Image(systemName: "folder")
                    TextField("Semester", text: Binding(get: { s.name }, set: { v in var x = s; x.name = v; model.save(x) })).textFieldStyle(.plain).fontWeight(.semibold)
                    Spacer()
                    IconButton(icon: "trash", label: "Delete semester") { model.deleteSemester(s) }
                }.padding(.vertical, 6)
                ForEach(model.lib.courses.filter { $0.semesterId == s.id }) { c in
                    HStack {
                        CourseColorDot(course: c)
                        TextField("Course", text: Binding(get: { c.name }, set: { v in var x = c; x.name = v; model.save(x) })).textFieldStyle(.plain)
                        Spacer()
                        Toggle("", isOn: Binding(get: { c.isVisible }, set: { v in var x = c; x.isVisible = v; model.save(x) }))
                            .toggleStyle(.switch).labelsHidden().help("Visible")
                        IconButton(icon: "trash", label: "Delete course") { model.deleteCourse(c) }
                    }.padding(.leading, 24).padding(.vertical, 4)
                }
                if s.id != model.lib.semesters.last?.id { Divider() }
            }
        }
    }
}

// MARK: Appearance

struct AppearanceTab: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.md) var md
    var body: some View {
        Section2(title: "App Theme Mode") {
            Segmented(options: [("dark", "Dark"), ("light", "Light"), ("system", "System")], selection: settingBinding(model, \.themeMode)).padding(.vertical, 10)
        }
        Section2(title: "Color Palette & Dynamic Theme") {
            VStack(alignment: .leading, spacing: 10) {
                swatch("dynamic_background", "Match Timer Background", model.seed(forBackground: model.backgroundId), dynamic: true)
                HStack(spacing: 12) {
                    ForEach(SceneLibrary.presets) { p in swatch(p.id, p.name, RGB(hex: p.seed)!) }
                }
            }.padding(.vertical, 10)
            Divider()
            ToggleRow(title: "Sync theme across Calendar, Tasks, Status Bar & Timer", isOn: settingBinding(model, \.syncThemeGlobally))
        }
        Section2(title: "Layout") {
            ToggleRow(title: "Floating Panels", subtitle: "On: one continuous background with a floating glass sidebar and floating Focus cards. Off: the classic docked sidebars with dividers.",
                      isOn: settingBinding(model, \.floatingSidebar))
        }
        Section2(title: "Timer Background") {
            ToggleRow(title: "Change background every new session", isOn: settingBinding(model, \.rotateBackgroundEverySession))
                .onDisappear { model.thumbnails.release() }
            Divider()
            // Built-in scenes grouped by category, then your own backgrounds.
            ForEach(SceneLibrary.categories, id: \.self) { cat in
                Text(cat).font(.system(size: 12, weight: .semibold)).foregroundStyle(md.onSurfaceVariant)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 12)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
                    ForEach(SceneLibrary.scenes.filter { ($0.category ?? SceneLibrary.categories[0]) == cat }) { s in thumb(s.id, s.name) }
                }.padding(.top, 2)
            }
            Text("Your Backgrounds").font(.system(size: 12, weight: .semibold)).foregroundStyle(md.onSurfaceVariant)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 12)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
                ForEach(model.customBackgrounds) { c in
                    thumb(c.id, "Custom").contextMenu { Button("Remove", role: .destructive) { model.removeCustomBackground(c) } }
                }
                Button { model.addCustomBackground() } label: {
                    VStack(spacing: 4) { Image(systemName: "plus"); Text("Add Custom Background").font(.system(size: 11)) }
                        .frame(maxWidth: .infinity).frame(height: 78)
                        .background(md.surfaceHighest, in: RoundedRectangle(cornerRadius: Radius.row))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain)
            }.padding(.vertical, 10)
            Text("Custom backgrounds stay on this Mac; built-in scenes sync by name.").font(.caption).foregroundStyle(md.onSurfaceVariant).padding(.bottom, 8)
        }
    }

    func swatch(_ id: String, _ name: String, _ seed: RGB, dynamic: Bool = false) -> some View {
        let on = model.settings.colorSource == id
        return Button { model.updateSettings { $0.colorSource = id } } label: {
            HStack(spacing: 8) {
                ZStack {
                    Circle().fill(Color(M3.scheme(seed: seed, dark: model.isDark).primary)).frame(width: 28, height: 28)
                    if dynamic { Image(systemName: "photo").font(.system(size: 11)).foregroundStyle(.white) }
                }
                .overlay(Circle().stroke(on ? md.onSurface : .clear, lineWidth: 2).padding(-3))
                if dynamic { Text(name).font(.system(size: 13, weight: on ? .semibold : .regular)) }
            }.contentShape(Rectangle())
        }.buttonStyle(.plain).help(name)
    }

    func thumb(_ id: String, _ name: String) -> some View {
        let on = model.settings.selectedBackgroundId == id
        return Button { model.updateSettings { $0.selectedBackgroundId = id } } label: {
            ZStack(alignment: .bottomLeading) {
                ThumbImage(thumbs: model.thumbnails, id: id, photo: model.customBackgrounds.first { $0.id == id }?.url)
                // Soft dark shade under the name so it reads on light scenes too.
                LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .top, endPoint: .bottom).frame(height: 30)
                Text(name).font(.system(size: 10, weight: .semibold)).foregroundStyle(.white).shadow(radius: 2).padding(6)
            }
            .frame(maxWidth: .infinity).frame(height: 78)
            .clipShape(RoundedRectangle(cornerRadius: Radius.row))
            .overlay(RoundedRectangle(cornerRadius: Radius.row).stroke(on ? md.primary : .clear, lineWidth: 3))
        }.buttonStyle(.plain)
    }
}

/// One picker thumbnail; only it redraws when its picture arrives.
struct ThumbImage: View {
    @ObservedObject var thumbs: Thumbnails
    let id: String
    let photo: URL?
    var body: some View {
        if let img = thumbs.image(id, photo: photo) {
            Image(decorative: img, scale: 1).resizable().scaledToFill().frame(height: 78).clipped().transition(.opacity)
        } else {
            Color.black.opacity(0.15).frame(height: 78)
        }
    }
}

// MARK: About

struct AboutTab: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.md) var md
    var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0 (development build)" }
    var body: some View {
        Section2(title: "College Pomodoro") {
            row("Version", version)
            Divider()
            row("OS build", "macOS \(ProcessInfo.processInfo.operatingSystemVersionString) · \(machine())")
            Divider()
            UpdateRow(updater: model.updater)
            Divider()
            row("Data folder", Store.defaultURL.deletingLastPathComponent().path)
        }
        Section2(title: "Keyboard Shortcuts") {
            ForEach([("⌘ ↩", "Start / pause the timer"), ("⇧⌘ ↩", "Complete the session"), ("⌥⌘ R", "Reset the timer"),
                     ("⌘ 1 / 2 / 3", "Today / Calendar / Focus Timer"), ("⇧⌘ S", "Sync now"), ("⌘ ,", "Settings")], id: \.0) { k in
                HStack { Text(k.0).font(.system(.body, design: .monospaced)).frame(width: 120, alignment: .leading); Text(k.1); Spacer() }.padding(.vertical, 5)
            }
        }
        Section2(title: "Backup") {
            HStack {
                Text("Export every semester, course, task, focus record and setting as JSON.").font(.callout)
                Spacer()
                PillButton(title: "Export Local Backup (.json)", icon: "square.and.arrow.up", kind: .tonal) { model.exportBackup() }
            }.padding(.vertical, 8)
        }
    }
    func row(_ k: String, _ v: String) -> some View {
        HStack(alignment: .top) { Text(k).frame(width: 120, alignment: .leading); Text(v).foregroundStyle(md.onSurfaceVariant).textSelection(.enabled); Spacer() }.padding(.vertical, 7)
    }
    func machine() -> String {
        #if arch(arm64)
        return "Apple Silicon"
        #else
        return "Intel"
        #endif
    }
}

struct UpdateRow: View {
    @ObservedObject var updater: Updater
    @Environment(\.md) var md
    var body: some View {
        HStack(spacing: 8) {
            Text("Updates").frame(width: 120, alignment: .leading)
            Text(updater.status).foregroundStyle(md.onSurfaceVariant).fixedSize(horizontal: false, vertical: true)
            Spacer()
            if updater.available != nil {
                PillButton(title: updater.busy ? "Updating…" : "Update & restart", icon: "arrow.down.circle") { Task { await updater.install() } }
                    .disabled(updater.busy)
            }
            PillButton(title: "Check update", icon: "arrow.triangle.2.circlepath", kind: .tonal) { Task { await updater.check(manual: true) } }
                .disabled(updater.busy)
        }.padding(.vertical, 7)
    }
}


/// A course's color dot; click it to choose from the swatches (or any color with "+").
struct CourseColorDot: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.md) var md
    let course: Course
    @State private var open = false
    var body: some View {
        Button { open = true } label: { Circle().fill(Color(hex: course.colorHex)).frame(width: 14, height: 14) }
            .buttonStyle(.plain).help("Change color")
            .popover(isPresented: $open) {
                ColorSwatches(selection: course.colorHex) { hex in
                    if var c = model.lib.courses.first(where: { $0.id == course.id }) { c.colorHex = hex; model.save(c) }
                }
                .padding(14).environment(\.md, md)
            }
    }
}
