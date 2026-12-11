// Headless tool for testing pairing/sync against the Windows app (mirrors windows cpomo-cli).
//   cpomo-mac-cli <db> serve [--pair] | join <host> <port> <code> | add <title> | list | sync
import Foundation
import PomodoroCore

let args = Array(CommandLine.arguments.dropFirst())
guard args.count >= 2 else {
    print("usage: cpomo-mac-cli <db> serve [--pair] | join <host> <port> <code> | add <title> | list | sync")
    exit(2)
}
let store = try Store(url: URL(fileURLWithPath: args[0]))
let svc = SyncService(store: store) { e in FileHandle.standardError.write("event: \(e)\n".data(using: .utf8)!) }
if let name = ProcessInfo.processInfo.environment["CPOMO_DEVICE_NAME"] { svc.deviceName = name }

switch args[1] {
case "serve":
    svc.start()
    try await Task.sleep(nanoseconds: 1_000_000_000)
    print("listening on port \(svc.port) as \(svc.deviceName) (\(svc.deviceId))")
    if args.count > 2, args[2] == "--pair" { print("PAIRING CODE \(svc.openPairing())") }
    fflush(stdout)
    while true { try await Task.sleep(nanoseconds: 3_600_000_000_000) }
case "join":
    do {
        let name = try await svc.join(host: args[2], port: UInt16(args[3])!, code: args[4])
        print("PAIRED with \(name)")
        try await Task.sleep(nanoseconds: 2_000_000_000)
    } catch {
        print("PAIR FAILED: \(error.localizedDescription)")
        exit(1)
    }
case "import":
    let text = try String(contentsOf: URL(fileURLWithPath: args[2]), encoding: .utf8)
    print(SyllabusImport.apply(try SyllabusImport.parse(text), to: store).message)
case "add":
    store.save(StudyTask(title: args[2...].joined(separator: " "), type: .test, estimatedPomodoros: 3, dueDate: DateUtil.dayString(Date())))
    print("added")
case "demo":
    // Sample semester data for screenshots/tests.
    let fall = Semester(name: "Fall 2026", sortOrder: 1), spring = Semester(name: "Spring 2027", sortOrder: 2)
    store.save(fall); store.save(spring)
    let courses = [Course(semesterId: fall.id, name: "Calculus 1", colorHex: "#80CBC4", sortOrder: 1),
                   Course(semesterId: fall.id, name: "AC Circuit Analysis", colorHex: "#F48FB1", sortOrder: 2),
                   Course(semesterId: fall.id, name: "Engineering Graphics 1", colorHex: "#90CAF9", sortOrder: 3),
                   Course(semesterId: spring.id, name: "Automation 1", colorHex: "#FFCC80", sortOrder: 4)]
    courses.forEach(store.save)
    let today = Date(), cal = Calendar.current
    func day(_ n: Int) -> String { DateUtil.dayString(cal.date(byAdding: .day, value: n, to: today)!) }
    let items: [(Int, String, StudyType, Int, Int)] = [
        (0, "Midterm review: limits & derivatives", .test, 4, 0), (0, "Problem set 7", .task, 2, 0),
        (1, "Phasor lab write-up", .task, 3, 1), (0, "Orthographic projection plate", .weekStudy, 2, 2),
        (2, "PLC ladder logic reading", .weekStudy, 2, 3), (5, "Circuits quiz 3", .test, 3, 1), (9, "Final project sketches", .task, 5, 2)]
    for (i, it) in items.enumerated() {
        var t = StudyTask(courseId: courses[it.4].id, title: it.1, type: it.2, estimatedPomodoros: it.3, dueDate: day(it.0), sortOrder: i)
        if i == 0 { t.completedPomodoros = 2 }
        store.save(t)
    }
    let start = cal.date(bySettingHour: 9, minute: 10, second: 0, of: today)!
    for k in 0..<3 {
        let s = start.addingTimeInterval(Double(k) * 1800)
        store.save(FocusSession(taskId: nil, courseId: courses[k % 2].id, mode: .pomodoro, durationSeconds: 1500,
                                startedAt: Int64(s.timeIntervalSince1970 * 1000), endedAt: Int64(s.timeIntervalSince1970 * 1000) + 1_500_000, backgroundId: "misty_lake"))
    }
    store.save(Profile(username: "Alex"))
    print("demo data added")
case "list":
    let tasks = store.all(StudyTask.self)
    for t in tasks {
        print("- [\(t.isCompleted ? "x" : " ")] \(t.title) (\(t.type.label), \(t.completedPomodoros)/\(t.estimatedPomodoros) pomodoros, due \(t.dueDate ?? "-"))")
    }
    let settings = store.get(Tables.settings, "settings").flatMap(Settings.from) ?? .standard
    print("\(tasks.count) task(s); \(store.all(FocusSession.self).count) focus session(s); settings pomodoro=\(settings.pomodoroMinutes)m")
case "sync":
    let n = await svc.syncAll()
    print("SYNCED with \(n) device(s); error: \(svc.lastError ?? "none")")
default:
    print("unknown command")
}
