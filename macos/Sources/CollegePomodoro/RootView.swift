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
            ProfileView().environmentObject(model).environment(\.md, md)
        }
        .sheet(isPresented: $model.showSettings) {
            SettingsView().environmentObject(model).environment(\.md, md)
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

/// Animation clock for the backdrop: time only advances while the timer runs, easing in and out
/// (like a slow start and stop) instead of jumping.
final class SceneAnimator {
    var t = 0.0
    var intensity = 0.0
    var last: Date?
    func step(_ now: Date, running: Bool) {
        let dt = min(0.1, last.map { now.timeIntervalSince($0) } ?? 0)
        last = now
        intensity += ((running ? 1 : 0) - intensity) * min(1, dt * 2.2)
        if intensity < 0.002 { intensity = 0 }
        t += dt * intensity
    }
}

/// The scene's moving parts (falling snow and petals, rain, fireflies, ripples, drifting mist, twinkling
/// stars, light motes…), drawn on top of the still picture. Animates only while the timer runs.
struct AnimatedSceneLayer: View {
    let sceneId: String
    let running: Bool
    @State private var animator = SceneAnimator()
    @State private var settled = true
    var body: some View {
        let scene = SceneLibrary.scene(sceneId)
        TimelineView(.animation(minimumInterval: 1.0 / 24, paused: !running && settled)) { tl in
            let _ = animator.step(tl.date, running: running)
            let img = scene.map { SceneLibrary.renderMoving($0, t: animator.t, intensity: animator.intensity, width: 960, height: 600) }
                ?? SceneLibrary.renderMotes(t: animator.t, intensity: animator.intensity, width: 960, height: 600)
            if let img {
                Image(decorative: img, scale: 1).resizable()
                    .interpolation((scene?.pixel ?? 0) > 1 ? .none : .medium)
                    .scaledToFill()
            }
        }
        .allowsHitTesting(false)
        // After a stop, keep drawing ~2.5 s so the motion eases out, then stop redrawing.
        .task(id: running) {
            if running { settled = false; return }
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            if !Task.isCancelled { settled = true }
        }
    }
}

/// The current timer scene, full window, behind everything.
struct SceneBackdrop: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        GeometryReader { geo in
            if let img = model.backgroundStill(model.backgroundId) {
                ZStack {
                    Image(decorative: img, scale: 1).resizable().scaledToFill()
                    AnimatedSceneLayer(sceneId: model.backgroundId, running: model.status == .running)
                }
                .frame(width: geo.size.width, height: geo.size.height).clipped()
                .id(model.backgroundId)
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 1.2), value: model.backgroundId)
        .allowsHitTesting(false)
        .ignoresSafeArea()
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
