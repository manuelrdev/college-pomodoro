// Snapshot of the store with smart-list filtering and metrics (mirrors windows/src/views.rs).
import Foundation

public let smartLists: [(key: String, title: String, icon: String)] = [
    ("today", "Today", "sun.max"), ("tomorrow", "Tomorrow", "sunrise"), ("this_week", "This Week", "calendar.badge.clock"),
    ("next_7_days", "Next 7 Days", "calendar"), ("planned", "Planned", "calendar.circle"), ("someday", "Someday", "tray"),
    ("events", "Events", "star"), ("completed", "Completed", "checkmark.circle"), ("overdue", "Overdue", "exclamationmark.circle"),
    ("all", "All", "square.stack"), ("high_priority", "High Priority", "flag.fill"), ("medium_priority", "Medium Priority", "flag"),
    ("low_priority", "Low Priority", "flag.slash"),
]

public struct Library {
    public var semesters: [Semester] = []
    public var courses: [Course] = []
    public var tasks: [StudyTask] = []
    public var sessions: [FocusSession] = []
    public var settings: Settings = .standard
    public var profile = Profile()

    public init() {}

    public init(store: Store) {
        semesters = store.all(Semester.self).sorted { ($0.sortOrder, $0.name) < ($1.sortOrder, $1.name) }
        courses = store.all(Course.self).sorted { ($0.sortOrder, $0.name) < ($1.sortOrder, $1.name) }
        tasks = store.all(StudyTask.self)
        sessions = store.all(FocusSession.self).sorted { $0.startedAt < $1.startedAt }
        if let r = store.get(Tables.settings, "settings"), !r.deleted, let s = Settings.from(r) { settings = s }
        if let r = store.get(Tables.profile, "profile"), let p = Profile.from(r) { profile = p }
    }

    public func course(_ id: String?) -> Course? { id.flatMap { id in courses.first { $0.id == id } } }
    public func task(_ id: String?) -> StudyTask? { id.flatMap { id in tasks.first { $0.id == id } } }

    func courseVisible(_ t: StudyTask) -> Bool {
        guard let c = course(t.courseId) else { return true }
        return c.isVisible && semesters.contains { $0.id == c.semesterId }
    }

    public func inList(_ key: String, _ t: StudyTask, today: Date = Date()) -> Bool {
        let cal = DateUtil.cal
        let today = cal.startOfDay(for: today)
        let due = t.due.map { cal.startOfDay(for: $0) }
        if key == "completed" { return t.isCompleted && courseVisible(t) }
        if t.isCompleted { return false }
        if key.hasPrefix("course:") { return t.courseId == String(key.dropFirst(7)) }
        if !courseVisible(t) { return false }
        let weekStart = cal.date(byAdding: .day, value: -(cal.component(.weekday, from: today) - 1), to: today)!
        func plus(_ d: Date, _ n: Int) -> Date { cal.date(byAdding: .day, value: n, to: d)! }
        switch key {
        case "today": return due == today
        case "tomorrow": return due == plus(today, 1)
        case "this_week": return due.map { $0 >= weekStart && $0 < plus(weekStart, 7) } ?? false
        case "next_7_days": return due.map { $0 >= today && $0 < plus(today, 7) } ?? false
        case "planned": return due != nil && !t.isSomeday
        case "someday": return t.isSomeday
        case "events": return t.type != .task
        case "overdue": return due.map { $0 < today } ?? false
        case "all": return true
        case "high_priority": return t.priority == .high
        case "medium_priority": return t.priority == .medium
        case "low_priority": return t.priority == .low
        default: return false
        }
    }

    public func list(_ key: String, query: String = "") -> [StudyTask] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return tasks.filter { inList(key, $0) }.filter {
            q.isEmpty || $0.title.lowercased().contains(q) || (course($0.courseId)?.name.lowercased().contains(q) ?? false)
        }
    }

    public func remainingMinutes(_ ts: [StudyTask]) -> Int {
        ts.filter { !$0.isCompleted }.reduce(0) { $0 + max($1.estimatedPomodoros - $1.completedPomodoros, 0) * settings.pomodoroMinutes }
    }

    public func focusSeconds(for ts: [StudyTask]) -> Int {
        let ids = Set(ts.map(\.id))
        return sessions.filter { $0.mode == .pomodoro && $0.taskId.map(ids.contains) == true }.reduce(0) { $0 + $1.durationSeconds }
    }

    /// (estimated minutes, tasks left, elapsed seconds, completed count)
    public func metrics(_ key: String) -> (Int, Int, Int, Int) {
        let open = list(key)
        let cal = DateUtil.cal
        let doneInScope = tasks.filter { t in
            guard t.isCompleted else { return false }
            var o = t; o.isCompleted = false
            let doneToday = t.completedAt.map { cal.isDateInToday(DateUtil.date(ms: $0)) } ?? false
            return inList(key, o) || (key == "today" && doneToday)
        }
        return (remainingMinutes(open), open.count, focusSeconds(for: open + doneInScope), doneInScope.count)
    }

    public func pomodoroSessions(on day: Date) -> [FocusSession] {
        sessions.filter { $0.mode == .pomodoro && DateUtil.cal.isDate(DateUtil.date(ms: $0.startedAt), inSameDayAs: day) }
    }
}

public enum Fmt {
    public static func minutes(_ m: Int) -> String {
        m < 60 ? "\(m)m" : (m % 60 == 0 ? "\(m / 60)h" : "\(m / 60)h \(m % 60)m")
    }
    public static func clock(_ seconds: Int) -> String { String(format: "%02d:%02d", max(seconds, 0) / 60, max(seconds, 0) % 60) }
    public static func relative(_ ms: Int64) -> String {
        let d = (DateUtil.nowMs() - ms) / 1000
        switch d {
        case ..<10: return "just now"
        case ..<60: return "\(d)s ago"
        case ..<3600: return "\(d / 60)m ago"
        case ..<86400: return "\(d / 3600)h ago"
        default: return "\(d / 86400)d ago"
        }
    }
}
