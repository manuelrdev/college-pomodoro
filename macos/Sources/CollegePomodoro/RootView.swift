import PomodoroCore
import SwiftUI

struct RootView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.colorScheme) var systemScheme

    var body: some View {
        let md = model.colors
        VStack(spacing: 0) {
            TopBar()
            HStack(spacing: 0) {
                SidebarView().frame(width: 272)
                ZStack(alignment: .bottom) {
                    content
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    if model.selection != "focus" && (model.status != .idle || model.activeTaskId != nil) {
                        FloatingTimerPill().padding(.bottom, 20).transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
            }
        }
        .background(md.background)
        .environment(\.md, md)
        .preferredColorScheme(model.settings.themeMode == "system" ? nil : (model.isDark ? .dark : .light))
        .tint(md.primary)
        .onAppear { model.systemDark = systemScheme == .dark }
        .onChange(of: systemScheme) { _, s in model.systemDark = s == .dark }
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
        .animation(.easeInOut(duration: 0.25), value: model.selection)
        .animation(.easeInOut(duration: 0.25), value: model.status)
    }

    @ViewBuilder var content: some View {
        switch model.selection {
        case "calendar": CalendarView()
        case "focus": FocusView()
        default: TaskListView(key: model.selection)
        }
    }
}

/// Top app bar: avatar + name on the left, ONLY the Settings gear on the right.
struct TopBar: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.md) var md
    var body: some View {
        HStack(spacing: 10) {
            Color.clear.frame(width: 70) // macOS traffic lights live here
            Avatar(profile: model.lib.profile, size: 28)
            Text(model.lib.profile.username.isEmpty ? "College Pomodoro" : model.lib.profile.username)
                .font(.system(size: 14, weight: .semibold)).foregroundStyle(md.onSurface)
            Spacer()
            IconButton(icon: "gearshape", label: "Settings", size: 34) { model.showSettings = true }
        }
        .padding(.horizontal, 12).frame(height: 52)
        .background(md.surfaceLow)
    }
}

struct FloatingTimerPill: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.md) var md
    var body: some View {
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
