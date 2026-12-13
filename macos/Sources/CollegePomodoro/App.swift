import AppKit
import PomodoroCore
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ n: Notification) {
        // Running from `swift run` has no bundle: make it a regular foreground app.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { false }
}

@main
struct CollegePomodoroApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup("College Pomodoro", id: "main") {
            RootView()
                .environmentObject(model)
                .environmentObject(model.syncTicker)
                .frame(minWidth: 1040, minHeight: 680)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1320, height: 860)
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") { model.showSettings = true }.keyboardShortcut(",")
            }
            CommandGroup(replacing: .newItem) {}
            CommandMenu("Timer") {
                Button(model.status == .running ? "Pause" : "Start Focus") { model.toggleTimer() }.keyboardShortcut(.return, modifiers: .command)
                Button("Complete Session") { model.completeTimer() }.keyboardShortcut(.return, modifiers: [.command, .shift])
                Button("Reset Timer") { model.resetTimer() }.keyboardShortcut("r", modifiers: [.command, .option])
            }
            CommandMenu("Go") {
                Button("Today") { model.selection = "today" }.keyboardShortcut("1")
                Button("Calendar") { model.selection = "calendar" }.keyboardShortcut("2")
                Button("Focus Timer") { model.selection = "focus" }.keyboardShortcut("3")
                Button("Check for Update…") { model.showSettings = true; model.settingsTab = "about"; Task { await model.updater.check(manual: true) } }
                Button("Sync Now") { Task { await model.sync.syncAll() } }.keyboardShortcut("s", modifiers: [.command, .shift])
            }
        }

        MenuBarExtra {
            MenuBarContent().environmentObject(model)
        } label: {
            Ticking { if model.status == .idle { Image(systemName: "timer") } else { Text(model.menuBarTitle).monospacedDigit() } }
                .environmentObject(model)
        }
    }
}

struct MenuBarContent: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        if let t = model.lib.task(model.activeTaskId) { Text(t.title) }
        Ticking { Text("\(model.timerMode.label) — \(Fmt.clock(model.displaySeconds))") }
        Divider()
        Button(model.status == .running ? "Pause" : (model.status == .paused ? "Resume" : "Start to Focus")) { model.toggleTimer() }
        if model.status != .idle { Button("Complete") { model.completeTimer() } }
        Divider()
        Button("Open College Pomodoro") {
            NSApp.activate(ignoringOtherApps: true)
            NSApp.windows.first { $0.canBecomeMain }?.makeKeyAndOrderFront(nil)
        }
        Button("Quit") { NSApp.terminate(nil) }.keyboardShortcut("q")
    }
}
