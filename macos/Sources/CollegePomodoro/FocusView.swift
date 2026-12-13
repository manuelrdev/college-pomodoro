import PomodoroCore
import SwiftUI

struct FocusView: View {
    @EnvironmentObject var model: AppModel

    /// The status panel grows and shrinks with the window: about a quarter of the content width, 280–440 pt.
    static func panelWidth(_ total: CGFloat) -> CGFloat { min(440, max(280, (total * 0.27).rounded())) }

    var body: some View {
        let md = model.timerColors
        GeometryReader { geo in
            HStack(spacing: 0) {
                // The canvas always takes the rest of the width, so the panel stays on the right edge.
                FocusCanvas().frame(maxWidth: .infinity, maxHeight: .infinity)
                if !model.focusMode {
                    StatusPanel().frame(width: Self.panelWidth(geo.size.width))
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
        }
        .environment(\.md, md)
    }
}

struct FocusCanvas: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.md) var md
    @State private var noiseOpen = false
    /// Focus mode: the minimal controls show for a moment after the mouse moves.
    @State private var showControls = false
    @State private var hideTask: Task<Void, Never>?
    @State private var lastPoke = PokeTime()

    func revealControls() {
        // Mouse moves arrive many times a second: restart the hide countdown at most ~3 times a second.
        let now = Date()
        if showControls, now.timeIntervalSince(lastPoke.date) < 0.3 { return }
        lastPoke.date = now
        withAnimation(.easeOut(duration: 0.25)) { showControls = true }
        hideTask?.cancel()
        hideTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if !Task.isCancelled { withAnimation(.easeIn(duration: 0.35)) { showControls = false } }
        }
    }

    var body: some View {
        ZStack {
            if !model.settings.floatingSidebar {
                LinearGradient(colors: [.black.opacity(0.15), .clear, .black.opacity(0.35)], startPoint: .top, endPoint: .bottom)
                    .allowsHitTesting(false)
            }

            VStack(spacing: 0) {
                topPill.padding(.top, titleRowHeight + 6)
                    .opacity(model.focusMode ? 0 : 1).offset(y: model.focusMode ? -60 : 0)
                Spacer()
                ZStack {
                    Circle().fill(.ultraThinMaterial)
                        .frame(width: model.focusMode ? 340 * 1.38 : 340, height: model.focusMode ? 340 * 1.38 : 340)
                    Dial(glass: false).frame(width: 340, height: 340)
                        .scaleEffect(model.focusMode ? 1.38 : 1)
                }
                    .contentShape(Circle())
                    .onTapGesture { if model.focusMode { model.status == .running ? model.pauseTimer() : model.startTimer() } }
                Spacer().frame(height: 28)
                actions.opacity(model.focusMode ? 0 : 1).offset(y: model.focusMode ? 22 : 0).allowsHitTesting(!model.focusMode)
                Spacer()
                ZStack {
                    bottomControls.opacity(model.focusMode ? 0 : 1).offset(y: model.focusMode ? 60 : 0).allowsHitTesting(!model.focusMode)
                    if model.focusMode && showControls { focusControls.transition(.opacity.combined(with: .offset(y: 16))) }
                }
                .padding(.bottom, 24)
            }
            if model.focusMode && showControls {
                Text("Press Esc or move the mouse to show controls")
                    .font(.system(size: 12)).foregroundStyle(.white.opacity(0.75))
                    .padding(.horizontal, 14).padding(.vertical, 6)
                    .background(.ultraThinMaterial, in: Capsule())
                    .frame(maxHeight: .infinity, alignment: .top).padding(.top, 22)
                    .transition(.opacity)
            }
            // Esc leaves focus mode.
            Button("") { model.focusMode = false }.keyboardShortcut(.cancelAction).opacity(0).frame(width: 0, height: 0)
        }
        .clipped()
        .contentShape(Rectangle())
        .onContinuousHover { phase in if model.focusMode, case .active = phase { revealControls() } }
        .onChange(of: model.focusMode) { _, on in if on { revealControls() } else { showControls = false } }
        .animation(.spring(response: 0.6, dampingFraction: 0.85), value: model.focusMode)
    }

    /// Focus mode's minimal bar: pause/resume and leave focus mode.
    var focusControls: some View {
        HStack(spacing: 10) {
            control(model.status == .running ? "pause.fill" : "play.fill", model.status == .running ? "Pause" : (model.status == .paused ? "Resume" : "Start Focus")) {
                model.status == .running ? model.pauseTimer() : model.startTimer()
            }
            control("arrow.down.right.and.arrow.up.left", "Exit Fullscreen") { model.focusMode = false }
        }
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(md.onSurface)
    }

    var topPill: some View {
        HStack(spacing: 10) {
            Menu {
                Button("No task") { model.activeTaskId = nil }
                ForEach(model.lib.list("all")) { t in
                    Button(taskLabel(t)) { model.activeTaskId = t.id }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "scope")
                    Text(model.lib.task(model.activeTaskId).map(taskLabel) ?? "Select a task to focus on").lineLimit(1)
                    Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold))
                }
            }
            .menuStyle(.borderlessButton).fixedSize()
            if model.settings.rotateBackgroundEverySession {
                Rectangle().fill(md.onSurface.opacity(0.25)).frame(width: 1, height: 16)
                Label("Background changes every session", systemImage: "photo.on.rectangle.angled")
                    .font(.system(size: 11)).foregroundStyle(md.onSurfaceVariant)
            }
        }
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(md.onSurface)
        .padding(.horizontal, 16).frame(height: 40)
        .background(.ultraThinMaterial, in: Capsule())
        .background(md.surface.opacity(0.45), in: Capsule())
    }

    func taskLabel(_ t: StudyTask) -> String {
        model.lib.course(t.courseId).map { "\($0.name) — \(t.title)" } ?? t.title
    }

    @ViewBuilder var actions: some View {
        HStack(spacing: 12) {
            switch model.status {
            case .idle:
                PillButton(title: model.timerMode == .pomodoro || model.timerMode == .stopwatch ? "Start to Focus" : "Start \(model.timerMode.label)", icon: "play.fill", large: true) { model.startTimer() }
            case .running:
                PillButton(title: "Pause", icon: "pause.fill", large: true) { model.pauseTimer() }
                if model.timerMode == .stopwatch { PillButton(title: "Complete", icon: "checkmark", kind: .tonal, large: true) { model.completeTimer() } }
            case .paused:
                PillButton(title: "Resume", icon: "play.fill", large: true) { model.startTimer() }
                PillButton(title: "Complete", icon: "checkmark", kind: .tonal, large: true) { model.completeTimer() }
                IconButton(icon: "arrow.counterclockwise", label: "Reset without logging", size: 44, tint: md.onSurface) { model.resetTimer() }
                    .background(.ultraThinMaterial, in: Circle())
            }
        }
    }

    var bottomControls: some View {
        HStack(spacing: 8) {
            control("arrow.up.left.and.arrow.down.right", "Fullscreen") { model.focusMode = true }
            Menu {
                ForEach(TimerMode.allCases) { m in
                    Button(m == model.timerMode ? "✓ \(m.label)" : m.label) { model.setMode(m) }.disabled(model.status != .idle)
                }
            } label: { Label(model.timerMode.label, systemImage: "timer") }
                .menuStyle(.borderlessButton).fixedSize()
                .padding(.horizontal, 14).frame(height: 40).background(.ultraThinMaterial, in: Capsule())
            Button { noiseOpen = true } label: {
                Label(AudioCatalog.noises.first { $0.0 == model.settings.whiteNoise }?.1 ?? "White Noise", systemImage: "waveform")
                    .padding(.horizontal, 14).frame(height: 40).background(.ultraThinMaterial, in: Capsule())
            }
            .buttonStyle(.plain)
            .popover(isPresented: $noiseOpen) { NoisePicker().environmentObject(model).environment(\.md, md) }
        }
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(md.onSurface)
    }

    func control(_ icon: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(label, systemImage: icon).padding(.horizontal, 14).frame(height: 40).background(.ultraThinMaterial, in: Capsule())
        }.buttonStyle(.plain)
    }
}

struct NoisePicker: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.md) var md
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("White Noise").font(.headline)
            ForEach(AudioCatalog.noises, id: \.0) { n in
                Button {
                    model.updateSettings { $0.whiteNoise = n.0 }
                    model.audio.setNoise(model.status == .running ? n.0 : "none", volume: Float(model.settings.whiteNoiseVolume))
                } label: {
                    HStack { Text(n.1); Spacer(); if model.settings.whiteNoise == n.0 { Image(systemName: "checkmark").foregroundStyle(md.primary) } }
                        .contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            HStack {
                Image(systemName: "speaker.fill")
                Slider(value: Binding(get: { model.settings.whiteNoiseVolume }, set: { v in
                    model.updateSettings { $0.whiteNoiseVolume = v }
                    if model.status == .running { model.audio.setNoise(model.settings.whiteNoise, volume: Float(v)) }
                }), in: 0...1)
                Image(systemName: "speaker.wave.3.fill")
            }
            Text("Plays while a focus session is running.").font(.caption).foregroundStyle(md.onSurfaceVariant)
        }
        .padding(16).frame(width: 260).background(md.surfaceHigh)
    }
}

/// Large circular tick-mark dial with a progress arc.
struct Dial: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.md) var md
    /// The frosted backing; off when the caller draws it (focus mode scales the face, and a blur can't be scaled).
    var glass = true
    var body: some View {
        Ticking {
        ZStack {
            if glass { Circle().fill(.ultraThinMaterial) }
            Circle().fill(md.surface.opacity(0.5))
            ForEach(0..<60, id: \.self) { i in
                let lit = Double(i) / 60 < model.progress
                Capsule().fill(lit ? md.primary : md.onSurface.opacity(0.25))
                    .frame(width: i % 5 == 0 ? 3 : 2, height: i % 5 == 0 ? 14 : 8)
                    .offset(y: -150)
                    .rotationEffect(.degrees(Double(i) * 6))
            }
            Circle().trim(from: 0, to: model.progress)
                .stroke(md.primary, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90)).padding(36)
                .animation(.linear(duration: 0.25), value: model.progress)
            VStack(spacing: 6) {
                Text(Fmt.clock(model.displaySeconds)).font(.system(size: 64, weight: .light)).monospacedDigit().foregroundStyle(md.onSurface)
                Text(model.status == .paused ? "Paused" : model.timerMode.label).font(.system(size: 14, weight: .medium)).foregroundStyle(md.onSurfaceVariant)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(model.timerMode.label), \(Fmt.clock(model.displaySeconds)) \(model.timerMode == .stopwatch ? "elapsed" : "remaining")")
        }
    }
}

struct StatusPanel: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.md) var md

    var body: some View {
        let today = model.lib.pomodoroSessions(on: Date())
        let seconds = today.reduce(0) { $0 + $1.durationSeconds }
        ScrollView {
            VStack(spacing: 12) {
                PanelCard {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Focus Time of Today").font(.system(size: 13, weight: .medium)).foregroundStyle(md.onSurfaceVariant)
                        Text(Fmt.minutes(seconds / 60)).font(.system(size: 40, weight: .semibold)).monospacedDigit().foregroundStyle(md.primary)
                        Text("\(today.count) session\(today.count == 1 ? "" : "s") completed").font(.system(size: 12)).foregroundStyle(md.onSurfaceVariant)
                    }
                }
                PanelCard {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Today").font(.system(size: 13, weight: .medium)).foregroundStyle(md.onSurfaceVariant)
                        let queue = model.lib.list("today")
                        if queue.isEmpty { Text("No tasks due today.").font(.caption).foregroundStyle(md.onSurfaceVariant) }
                        ForEach(queue) { t in
                            HStack(spacing: 10) {
                                CircleCheck(done: t.isCompleted, color: model.lib.course(t.courseId).map { Color(hex: $0.colorHex) } ?? md.outline) { model.toggleComplete(t) }
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(t.title).lineLimit(1).foregroundStyle(md.onSurface).font(.system(size: 13))
                                    Text("\(t.completedPomodoros)/\(t.estimatedPomodoros) Pomodoros").font(.system(size: 10)).foregroundStyle(md.onSurfaceVariant)
                                }
                                Spacer()
                                IconButton(icon: model.activeTaskId == t.id ? "scope" : "play.fill", label: "Focus on this task", size: 26,
                                           tint: md.onPrimary, filled: true) { model.focus(on: t, start: model.status == .idle) }
                            }
                        }
                    }
                }
                PanelCard { Timeline(sessions: today) }
                if model.settings.enableFocusRanking { PanelCard { Ranking() } }
                if model.settings.enableForest { PanelCard { Forest(count: today.count) } }
            }
            .padding(16).padding(.top, titleRowHeight - 10)
        }
        .modifier(StatusColumn(md: md, floating: model.settings.floatingSidebar))
    }
}

/// Docked: the classic tinted column with a divider. Floating Panels: no column at all, the cards float.
struct StatusColumn: ViewModifier {
    let md: Palette
    let floating: Bool
    func body(content: Content) -> some View {
        if floating { content } else { content.sideGlass(md, edge: .leading) }
    }
}

/// A status-panel card: a plain surface card when docked, its own frosted-glass card when floating.
struct PanelCard<Content: View>: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.md) var md
    @ViewBuilder var content: Content
    var body: some View {
        if model.settings.floatingSidebar {
            content.padding(16).frame(maxWidth: .infinity, alignment: .leading).floatingCardGlass(md)
        } else {
            Card(fill: md.surface) { content }
        }
    }
}

/// Today's focus records on a horizontal time bar (09:00 → now).
struct Timeline: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.md) var md
    let sessions: [FocusSession]
    var body: some View {
        let cal = DateUtil.cal
        let dayStart = cal.startOfDay(for: Date())
        let earliest = sessions.map { DateUtil.date(ms: $0.startedAt) }.min() ?? Date()
        let startHour = min(9, cal.component(.hour, from: earliest))
        let start = cal.date(byAdding: .hour, value: startHour, to: dayStart)!
        let end = max(Date(), start.addingTimeInterval(3600))
        let span = end.timeIntervalSince(start)
        VStack(alignment: .leading, spacing: 8) {
            Text("Today's Focus Time Records").font(.system(size: 13, weight: .medium)).foregroundStyle(md.onSurfaceVariant)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(md.surfaceHighest)
                    ForEach(sessions) { s in
                        let x = DateUtil.date(ms: s.startedAt).timeIntervalSince(start) / span * geo.size.width
                        let w = max(3, Double(s.durationSeconds) / span * geo.size.width)
                        RoundedRectangle(cornerRadius: 3).fill(md.primary)
                            .frame(width: w, height: 18).offset(x: max(0, x))
                            .help(tooltip(s))
                    }
                }
            }.frame(height: 18)
            HStack {
                Text(start.formatted(date: .omitted, time: .shortened))
                Spacer()
                Text(end.formatted(date: .omitted, time: .shortened))
            }.font(.system(size: 10)).monospacedDigit().foregroundStyle(md.onSurfaceVariant)
        }
    }
    func tooltip(_ s: FocusSession) -> String {
        let course = model.lib.course(s.courseId)?.name ?? "No course"
        let task = model.lib.task(s.taskId)?.title ?? "No task"
        return "\(course) — \(task)\n\(DateUtil.date(ms: s.startedAt).formatted(date: .omitted, time: .shortened)) · \(Fmt.minutes(s.durationSeconds / 60))"
    }
}

struct Ranking: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.md) var md
    var body: some View {
        let weekAgo = DateUtil.nowMs() - 7 * 86_400_000
        var totals: [String: Int] = [:]
        for s in model.lib.sessions where s.mode == .pomodoro && s.startedAt > weekAgo { totals[s.courseId ?? "", default: 0] += s.durationSeconds }
        let ranked = totals.sorted { $0.value > $1.value }.prefix(5)
        let maxV = Double(ranked.first?.value ?? 1)
        return VStack(alignment: .leading, spacing: 8) {
            Text("Focus Time Ranking · 7 days").font(.system(size: 13, weight: .medium)).foregroundStyle(md.onSurfaceVariant)
            if ranked.isEmpty { Text("No focus sessions this week yet.").font(.caption).foregroundStyle(md.onSurfaceVariant) }
            ForEach(Array(ranked.enumerated()), id: \.offset) { i, e in
                let c = model.lib.course(e.key)
                HStack {
                    Text("\(i + 1)").monospacedDigit().foregroundStyle(md.onSurfaceVariant).frame(width: 14)
                    Text(c?.name ?? "No course").lineLimit(1).frame(width: 110, alignment: .leading)
                    GeometryReader { g in Capsule().fill(c.map { Color(hex: $0.colorHex) } ?? md.primary).frame(width: g.size.width * Double(e.value) / maxV) }.frame(height: 8)
                    Text(Fmt.minutes(e.value / 60)).monospacedDigit().font(.system(size: 11))
                }.font(.system(size: 12)).foregroundStyle(md.onSurface)
            }
        }
    }
}

struct Forest: View {
    @Environment(\.md) var md
    let count: Int
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Forest").font(.system(size: 13, weight: .medium)).foregroundStyle(md.onSurfaceVariant)
            if count == 0 { Text("Each completed Pomodoro grows a tree here.").font(.caption).foregroundStyle(md.onSurfaceVariant) }
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(26)), count: 8), spacing: 6) {
                ForEach(0..<count, id: \.self) { _ in Image(systemName: "tree.fill").foregroundStyle(md.primary).font(.system(size: 18)) }
            }
        }
    }
}

/// When the focus-mode controls were last revealed (a class, so updating it does not redraw the view).
final class PokeTime { var date = Date.distantPast }
