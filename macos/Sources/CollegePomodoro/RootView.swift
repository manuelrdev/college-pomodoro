import IOSurface
import PomodoroCore
import SwiftUI

struct RootView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.colorScheme) var systemScheme

    var body: some View {
        let md = model.colors
        Group {
            if model.onboardingActive || model.lib.profile.username.trimmingCharacters(in: .whitespaces).isEmpty {
                OnboardingView().transition(.opacity)
            } else {
                ZStack(alignment: .topTrailing) {
                    // The timer's scene sits behind the whole window; panels are frosted glass over it.
                    SceneBackdrop()
                    // Floating sidebar: one even tint over the whole window (no column behind the card),
                    // so the wallpaper runs continuously and shows in the gap around the floating panel.
                    if model.settings.floatingSidebar && model.selection != "focus" {
                        model.colors.background.opacity(0.55).ignoresSafeArea().allowsHitTesting(false).transition(.opacity)
                    }
                    // Focus screen with Floating Panels: the timer's soft shading spans the whole window (no seam).
                    if model.settings.floatingSidebar && model.selection == "focus" {
                        LinearGradient(colors: [.black.opacity(0.15), .clear, .black.opacity(0.35)], startPoint: .top, endPoint: .bottom)
                            .ignoresSafeArea().allowsHitTesting(false).transition(.opacity)
                    }
                    HStack(spacing: 0) {
                        let floating = model.settings.floatingSidebar
                        if !model.focusMode {
                        VStack(spacing: 0) {
                            // Room for the macOS window buttons (inside the panel when it floats).
                            Color.clear.frame(height: floating ? 42 : titleRowHeight)
                            SidebarProfileButton().padding(.horizontal, 12).padding(.bottom, 6)
                            SidebarView()
                        }
                        .frame(width: 272)
                        .modifier(SidePanel(md: md, floating: floating))
                        .transition(.move(edge: .leading).combined(with: .opacity))
                        }
                        ZStack(alignment: .bottom) {
                            content
                                .id(model.selection == "focus" ? "focus" : (model.selection == "calendar" ? "calendar" : "list"))
                                .transition(.opacity)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                            if model.selection != "focus" && (model.status != .idle || model.activeTaskId != nil) {
                                FloatingTimerPill().padding(.bottom, 20).transition(.move(edge: .bottom).combined(with: .opacity))
                            }
                        }
                    }
                    if !model.focusMode {
                        IconButton(icon: "gearshape", label: "Settings", size: 28) { model.showSettings = true }
                            .padding(.top, 5).padding(.trailing, 10)
                    }
                }
                .ignoresSafeArea()
            }
        }
        // The top strip acts like a title bar: drag to move, double-click to fill the screen.
        .overlay(alignment: .top) {
            TitleBarStrip(insetButtons: model.settings.floatingSidebar).frame(height: titleRowHeight).padding(.leading, 96).padding(.trailing, 48).ignoresSafeArea()
        }
        .background(md.background)
        .environment(\.md, md)
        .preferredColorScheme(model.settings.themeMode == "system" ? nil : (model.isDark ? .dark : .light))
        .tint(md.primary)
        .onAppear { model.systemDark = systemScheme == .dark }
        .onChange(of: systemScheme) { _, s in model.systemDark = s == .dark }
        .animation(.smooth(duration: 0.5), value: model.onboardingActive)
        .sheet(isPresented: $model.showImport) {
            SyllabusImportSheet().environmentObject(model).environment(\.md, md)
        }
        .sheet(isPresented: $model.showProfile) {
            ProfileView().environmentObject(model).environmentObject(model.syncTicker).environment(\.md, md)
        }
        .sheet(isPresented: $model.showSettings) {
            SettingsView().environmentObject(model).environmentObject(model.syncTicker).environment(\.md, md)
        }
        .overlay(alignment: .top) {
            if let b = model.banner {
                Text(b).font(.callout).foregroundStyle(md.onPrimaryContainer)
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .background(md.primaryContainer, in: Capsule()).padding(.top, 60)
                    .onTapGesture { model.banner = nil }
                    .task(id: b) { try? await Task.sleep(nanoseconds: 5_000_000_000); if model.banner == b { model.banner = nil } }
            }
        }
        .animation(.smooth(duration: 0.35), value: model.selection)
        .animation(.smooth(duration: 0.35), value: model.status)
        .animation(.smooth(duration: 0.5), value: model.isDark)
        .animation(.smooth(duration: 0.35), value: model.settings.floatingSidebar)
        .animation(.smooth(duration: 0.5), value: model.focusMode)
        .onChange(of: model.selection) { _, v in if v != "focus" { model.focusMode = false } }
        .animation(.smooth(duration: 0.35), value: model.selection == "focus")
    }

    @ViewBuilder var content: some View {
        switch model.selection {
        // With the floating sidebar the tint is drawn once behind the whole window instead.
        case "calendar": CalendarView().padding(.top, titleRowHeight).glass(model.colors.background, model.settings.floatingSidebar ? 0 : 0.55)
        case "focus": FocusView()
        default: TaskListView(key: model.selection).padding(.top, titleRowHeight).glass(model.colors.background, model.settings.floatingSidebar ? 0 : 0.55)
        }
    }
}

/// Height of the thin row the macOS window buttons and the Settings gear share.
let titleRowHeight: CGFloat = 38

/// The current timer scene, full window, behind everything. Drawn at the screen's full resolution:
/// the still back layer (sky, stars, sun) once per size, the front layer (mountains with swaying pines,
/// mist, water, everything that moves) every display frame while animating.
struct SceneBackdrop: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        ZStack {
            LiveScene(sceneId: model.backgroundId, photo: model.customBackground(model.backgroundId), running: model.status == .running)
                .id(model.backgroundId)
                .transition(.opacity)
        }
        .animation(.easeInOut(duration: 1.2), value: model.backgroundId)
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }
}

struct LiveScene: NSViewRepresentable {
    let sceneId: String
    let photo: CGImage?
    let running: Bool
    func makeNSView(context: Context) -> LiveSceneView { LiveSceneView(sceneId: sceneId, photo: photo) }
    func updateNSView(_ v: LiveSceneView, context: Context) { v.running = running }
}

/// Two layers (back, front) filled by a display-synced loop. Frames are drawn off the main thread
/// (each one split across all cores); while a frame is being drawn, ticks are skipped, so a slow Mac
/// shows fewer frames rather than lagging. When the timer stops, the motion eases out to the rest pose
/// and the loop goes idle.
final class LiveSceneView: NSView {
    let scene: FocusScene?
    let photo: CGImage?
    var running = false { didSet { if running != oldValue { wake() } } }
    private let backLayer = CALayer(), frontLayer = CALayer()
    private var link: CADisplayLink?
    private var anim = SceneLibrary.Anim()
    private var lastTime: CFTimeInterval?
    private var busy = false, idle = false
    private var lastStart: CFTimeInterval = 0
    private var surfaces: [IOSurfaceRef] = [], surfaceSize = (0, 0), surfaceIndex = 0
    private var backSize = CGSize.zero, backGen = 0
    /// Resolution factor for the front layer, lowered automatically if frames take too long.
    private var quality = 1.0
    /// How many strips a frame is split into: as few as still draw it in time (each strip costs CPU).
    private var stripCount = SceneLibrary.stripRange.1
    private var framesSinceProbe = 0
    private static let queue = DispatchQueue(label: "cpomo.scene", qos: .userInteractive)
    /// CPOMO_FPS_LOG=1: print frames drawn per second (testing only).
    private static let fpsLog = ProcessInfo.processInfo.environment["CPOMO_FPS_LOG"] != nil
    private var frames = 0, frameMs = 0.0, fpsStart = CACurrentMediaTime()

    init(sceneId: String, photo: CGImage?) {
        scene = SceneLibrary.scene(sceneId)
        self.photo = photo
        super.init(frame: .zero)
        wantsLayer = true
        layer = CALayer()
        let pixel = (scene?.pixel ?? 0) > 1
        for l in [backLayer, frontLayer] {
            l.contentsGravity = .resizeAspectFill
            l.magnificationFilter = pixel ? .nearest : .linear
            l.actions = ["contents": NSNull(), "bounds": NSNull(), "position": NSNull()]
            layer?.addSublayer(l)
        }
        backLayer.contents = photo
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        backLayer.frame = bounds; frontLayer.frame = bounds
        CATransaction.commit()
        renderBackIfNeeded()
        wake()
    }

    override func viewDidChangeBackingProperties() { super.viewDidChangeBackingProperties(); backSize = .zero; needsLayout = true }

    private var pixelSize: CGSize {
        let sc = window?.backingScaleFactor ?? 2
        return CGSize(width: (bounds.width * sc).rounded(), height: (bounds.height * sc).rounded())
    }

    private func renderBackIfNeeded() {
        guard let scene, bounds.width > 1, bounds.height > 1 else { return }
        let size = pixelSize
        guard size != backSize else { return }
        backSize = size
        backGen += 1
        let gen = backGen
        Self.queue.async { [weak self] in
            let img = SceneLibrary.renderBack(scene, width: Int(size.width), height: Int(size.height))
            DispatchQueue.main.async {
                guard let self, gen == self.backGen else { return }
                CATransaction.begin(); CATransaction.setDisableActions(true)
                self.backLayer.contents = img
                CATransaction.commit()
            }
        }
    }

    /// Covered by other windows, minimized or on another Space: no frames are drawn until it shows again.
    private var hiddenFromView: Bool { !(window?.occlusionState.contains(.visible) ?? false) }
    private var occlusionObserver: NSObjectProtocol?

    private func wake() {
        idle = false
        guard window != nil, !hiddenFromView else { return }
        if link == nil {
            let l = displayLink(target: self, selector: #selector(tick(_:)))
            l.add(to: .main, forMode: .common)
            link = l
        }
        link?.isPaused = false
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let o = occlusionObserver { NotificationCenter.default.removeObserver(o); occlusionObserver = nil }
        if let w = window {
            occlusionObserver = NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: w, queue: .main) { [weak self] _ in
                guard let self else { return }
                if self.hiddenFromView { self.link?.isPaused = true; self.lastTime = nil } else { self.wake() }
            }
            wake()
        } else {
            link?.invalidate(); link = nil
        }
    }

    deinit { if let o = occlusionObserver { NotificationCenter.default.removeObserver(o) } }

    private var ticks = 0
    @objc private func tick(_ l: CADisplayLink) { ticks += 1; kick() }

    /// Draw the next frame unless one is in flight. Called by the display link and again as soon as a
    /// frame is on screen, so drawing runs back to back (up to the display rate) instead of waiting a tick.
    private func kick() {
        let now = CACurrentMediaTime()
        let dt = lastTime.map { now - $0 } ?? 0
        lastTime = now
        anim.step(dt: dt, running: running)
        // At rest and already drawn: nothing moves, so stop the loop until the timer starts again.
        if anim.k == 0 && !running && idle { link?.isPaused = true; lastTime = nil; return }
        // Nobody can see it: stop drawing (the occlusion observer wakes the loop when it shows again).
        if hiddenFromView { link?.isPaused = true; lastTime = nil; return }
        // At most ~60 frames a second (also on 120 Hz displays): smooth, without wasting the CPU.
        guard !busy, bounds.width > 1, now - lastStart >= 0.0155 else { return }
        lastStart = now
        busy = true
        let a = anim, size = pixelSize, scene = scene
        let atRest = a.k == 0 && !running
        // Quality in steps of 1/8, so the surfaces are only reallocated when a step changes (not every frame).
        let q = atRest ? 1 : max(0.5, min(1, (quality * 8).rounded() / 8))
        let (w, h) = SceneLibrary.drawSize(scene, width: max(1, Int(size.width * q)), height: max(1, Int(size.height * q)))
        // Three surfaces in rotation: one on screen, one queued, one being drawn.
        if surfaceSize != (w, h) { surfaces = (0..<3).compactMap { _ in SceneLibrary.makeSurface(width: w, height: h) }; surfaceSize = (w, h) }
        guard surfaces.count == 3 else { busy = false; return }
        surfaceIndex = (surfaceIndex + 1) % 3
        let surf = surfaces[surfaceIndex]
        let strips = stripCount
        Self.queue.async { [weak self] in
            let start = CACurrentMediaTime()
            SceneLibrary.renderFront(scene, a, into: surf, strips: strips)
            let ms = (CACurrentMediaTime() - start) * 1000
            DispatchQueue.main.async {
                guard let self else { return }
                CATransaction.begin(); CATransaction.setDisableActions(true)
                self.frontLayer.contents = surf
                CATransaction.commit()
                self.busy = false
                if atRest { self.idle = true }
                if !atRest { DispatchQueue.main.async { self.kick() } }
                // Keep ~60 fps for the least CPU: a frame drawn in 9–14 ms is on time. Faster than that, use fewer
                // strips (less total work), then full sharpness; slower, more strips first, and only then a
                // slightly smaller front layer.
                let (fewest, most) = SceneLibrary.stripRange
                self.framesSinceProbe += 1
                if ms > 14 && self.stripCount < most { self.stripCount = min(most, self.stripCount + 2); self.framesSinceProbe = 0 }
                else if ms > 20 { self.quality = max(0.5, self.quality * 0.92) }
                else if ms < 9 {
                    if self.quality < 1 { self.quality = min(1, self.quality * 1.04) }
                    else if self.stripCount > fewest { self.stripCount -= 1 }
                } else if self.framesSinceProbe >= 120 && self.stripCount > fewest {
                    // On time but not fast: every ~2 s try one strip fewer, so a busy moment that pushed the
                    // count up does not keep it there.
                    self.stripCount -= 1; self.framesSinceProbe = 0
                }
                if Self.fpsLog {
                    self.frames += 1; self.frameMs += ms
                    let el = CACurrentMediaTime() - self.fpsStart
                    if el >= 2 {
                        print(String(format: "fps %.1f, link %.1f/s, draw %.1f ms, size %dx%d, quality %.2f, strips %d, k %.2f", Double(self.frames) / el,
                                     Double(self.ticks) / el, self.frameMs / Double(max(1, self.frames)), w, h, q, strips, a.k))
                        self.ticks = 0
                        fflush(stdout)
                        self.frames = 0; self.frameMs = 0; self.fpsStart = CACurrentMediaTime()
                    }
                }
            }
        }
    }
}

extension View {
    /// Side panels: a darker, still see-through tint (the scene's shapes stay visible) with a soft darker edge.
    /// Floating sidebar: frosted dark glass. Midnight-navy tint at 68% over a strong blur, so the wallpaper
    /// glows through without hurting text contrast; a crisp 1px contour all round, a faint top highlight
    /// and a soft drop shadow so the card lifts off the background. Content is clipped to the rounded shape.
    func floatingGlass(_ md: Palette) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return self
            .clipShape(shape)
            .background {
                ZStack {
                    // Dark themes: midnight-navy glass. Light theme: light frosted glass so dark text stays readable.
                    Rectangle().fill(.ultraThinMaterial).environment(\.colorScheme, md.dark ? .dark : .light)
                    if md.dark { Color(red: 18 / 255, green: 24 / 255, blue: 38 / 255).opacity(0.68) } else { Color.white.opacity(0.55) }
                }
                .clipShape(shape)
                .shadow(color: .black.opacity(0.45), radius: 16, x: 0, y: 12)
                .allowsHitTesting(false)
            }
            .overlay {
                ZStack {
                    shape.strokeBorder(md.dark ? Color.white.opacity(0.14) : Color.black.opacity(0.10), lineWidth: 1)
                    // inner top highlight (like inset 0 1px 0 rgba(255,255,255,.08))
                    shape.inset(by: 1).stroke(
                        LinearGradient(colors: [Color.white.opacity(0.08), .clear], startPoint: .top, endPoint: .init(x: 0.5, y: 0.04)),
                        lineWidth: 1)
                }
                .allowsHitTesting(false)
            }
    }

    /// Floating Panels widget card: frosted dark glass (~58%), 15pt corners, 1px contour, top highlight, soft shadow.
    func floatingCardGlass(_ md: Palette) -> some View {
        let shape = RoundedRectangle(cornerRadius: 15, style: .continuous)
        return self
            .background {
                ZStack {
                    Rectangle().fill(.ultraThinMaterial).environment(\.colorScheme, md.dark ? .dark : .light)
                    if md.dark { Color(red: 18 / 255, green: 24 / 255, blue: 38 / 255).opacity(0.58) } else { Color.white.opacity(0.50) }
                }
                .clipShape(shape)
                .shadow(color: .black.opacity(0.35), radius: 12, x: 0, y: 8)
                .allowsHitTesting(false)
            }
            .overlay {
                ZStack {
                    shape.strokeBorder(md.dark ? Color.white.opacity(0.12) : Color.black.opacity(0.09), lineWidth: 1)
                    shape.inset(by: 1).stroke(
                        LinearGradient(colors: [Color.white.opacity(0.08), .clear], startPoint: .top, endPoint: .init(x: 0.5, y: 0.06)), lineWidth: 1)
                }
                .allowsHitTesting(false)
            }
    }

    func sideGlass(_ md: Palette, edge: Edge = .trailing) -> some View {
        background {
            ZStack {
                Color.black.opacity(0.30)
                md.surfaceLow.opacity(0.32)
            }
            .allowsHitTesting(false)
        }
        .overlay(alignment: edge == .trailing ? .trailing : .leading) {
            Rectangle().fill(Color.black.opacity(0.35)).frame(width: 1).allowsHitTesting(false)
        }
    }

    /// Tinted glass: the scene behind stays visible, dimmed with the theme colour so text stays readable.
    func glass(_ tint: Color, _ opacity: Double) -> some View {
        background {
            tint.opacity(opacity)
            .allowsHitTesting(false)
        }
    }
}

struct FloatingTimerPill: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.md) var md
    var body: some View {
        Ticking {
        HStack(spacing: 14) {
            ZStack {
                Circle().stroke(md.onSurface.opacity(0.12), lineWidth: 3)
                Circle().trim(from: 0, to: model.progress).stroke(md.primary, style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90))
            }.frame(width: 26, height: 26)
            Text(Fmt.clock(model.displaySeconds)).font(.system(size: 18, weight: .semibold)).monospacedDigit().foregroundStyle(md.onSurface)
            Text(model.lib.task(model.activeTaskId)?.title ?? model.timerMode.label)
                .lineLimit(1).frame(maxWidth: 220, alignment: .leading).foregroundStyle(md.onSurfaceVariant)
            IconButton(icon: model.status == .running ? "pause.fill" : "play.fill", label: model.status == .running ? "Pause" : "Start", size: 34, filled: true) {
                model.toggleTimer()
            }
            IconButton(icon: "arrow.up.left.and.arrow.down.right", label: "Expand focus timer", size: 34) { model.selection = "focus" }
        }
        .padding(.leading, 16).padding(.trailing, 8).frame(height: 52)
        .background(md.surfaceHigh, in: Capsule())
        .shadow(color: .black.opacity(0.25), radius: 16, y: 6)
        }
    }
}


/// An invisible title bar: drags the window; double-click makes it fill the screen (and back).
struct TitleBarStrip: NSViewRepresentable {
    var insetButtons = false
    final class StripView: NSView {
        var insetButtons = false { didSet { if insetButtons != oldValue { placeButtons() } } }
        private var defaults: (x: CGFloat, height: CGFloat)?
        private var observers: [NSObjectProtocol] = []

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            observers.forEach(NotificationCenter.default.removeObserver)
            observers = []
            guard let window else { return }
            for name in [NSWindow.didResizeNotification, NSWindow.didEndLiveResizeNotification,
                         NSWindow.didExitFullScreenNotification, NSWindow.didBecomeKeyNotification] {
                observers.append(NotificationCenter.default.addObserver(forName: name, object: window, queue: .main) { [weak self] _ in
                    self?.placeButtons()
                })
            }
            DispatchQueue.main.async { self.placeButtons() }
        }

        /// Floating sidebar: moves close/minimize/zoom inward and down so they sit inside the panel's corner.
        /// AppKit re-lays them out on resize, so this runs again after each resize and after full screen.
        func placeButtons() {
            guard let window, !window.styleMask.contains(.fullScreen),
                  let close = window.standardWindowButton(.closeButton),
                  let mini = window.standardWindowButton(.miniaturizeButton),
                  let zoom = window.standardWindowButton(.zoomButton),
                  let container = close.superview?.superview else { return }
            if defaults == nil { defaults = (close.frame.minX, container.frame.height) }
            // Card starts at (10, 10) with a 16pt corner: buttons sit 14pt in from its left edge, centred 26pt from the top.
            let x = insetButtons ? 24 : defaults!.x
            let height = insetButtons ? 52 : defaults!.height
            container.frame = NSRect(x: 0, y: window.frame.height - height, width: window.frame.width, height: height)
            let spacing = mini.frame.minX - close.frame.minX
            for (i, b) in [close, mini, zoom].enumerated() {
                b.setFrameOrigin(NSPoint(x: x + CGFloat(i) * spacing, y: (height - b.frame.height) / 2))
            }
        }
        override func mouseDown(with event: NSEvent) {
            guard let window else { return }
            // Double-click fills the screen (zoom) and back; it does not enter full-screen mode.
            if event.clickCount == 2 { fill(window) } else { window.performDrag(with: event) }
        }
        private var restore: NSRect?
        /// Fills the screen's usable area (below the menu bar, beside the Dock); a second double-click restores.
        private func fill(_ window: NSWindow) {
            guard let area = window.screen?.visibleFrame else { return }
            if let r = restore, window.frame.insetBy(dx: -2, dy: -2).contains(area) {
                window.setFrame(r, display: true, animate: true)
                restore = nil
            } else {
                restore = window.frame
                window.setFrame(area, display: true, animate: true)
            }
        }
        override var mouseDownCanMoveWindow: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    }
    func makeNSView(context: Context) -> NSView { let v = StripView(); v.insetButtons = insetButtons; return v }
    func updateNSView(_ nsView: NSView, context: Context) { (nsView as? StripView)?.insetButtons = insetButtons }
}

/// Edge-to-edge glass sidebar, or a floating rounded panel (Settings → Appearance → Floating sidebar).
struct SidePanel: ViewModifier {
    let md: Palette
    let floating: Bool
    func body(content: Content) -> some View {
        if floating {
            // Full height; the window buttons are moved inside its top corner (TitleBarStrip).
            content.floatingGlass(md).padding(10)
        } else {
            content.sideGlass(md)
        }
    }
}
