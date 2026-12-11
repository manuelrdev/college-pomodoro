// Shared data model (docs/PROTOCOL.md). JSON field names are the wire names.
import Foundation

public enum Tables {
    public static let semesters = "semesters"
    public static let courses = "courses"
    public static let tasks = "tasks"
    public static let focusSessions = "focus_sessions"
    public static let settings = "settings"
    public static let profile = "profile"
    public static let all = [semesters, courses, tasks, focusSessions, settings, profile]
}

/// One row of the generic `records` table and the sync wire format.
public struct Record: Equatable {
    public var table: String
    public var id: String
    public var updatedAt: Int64
    public var origin: String
    public var deleted: Bool
    public var data: [String: Any]

    public static func == (a: Record, b: Record) -> Bool {
        a.table == b.table && a.id == b.id && a.updatedAt == b.updatedAt && a.origin == b.origin && a.deleted == b.deleted
    }

    public var wire: [String: Any] {
        ["table": table, "id": id, "updated_at": updatedAt, "origin": origin, "deleted": deleted, "data": data]
    }

    public init(table: String, id: String, updatedAt: Int64, origin: String, deleted: Bool, data: [String: Any]) {
        self.table = table; self.id = id; self.updatedAt = updatedAt; self.origin = origin; self.deleted = deleted; self.data = data
    }

    public init?(wire w: [String: Any]) {
        guard let t = w["table"] as? String, let id = w["id"] as? String,
              let u = (w["updated_at"] as? NSNumber)?.int64Value, let o = w["origin"] as? String else { return nil }
        self.init(table: t, id: id, updatedAt: u, origin: o,
                  deleted: (w["deleted"] as? Bool) ?? ((w["deleted"] as? NSNumber)?.boolValue ?? false),
                  data: (w["data"] as? [String: Any]) ?? [:])
    }
}

// MARK: - JSON helpers

/// Overlay `incoming` on `defaults` (one level deep for nested objects) and decode.
func decodeMerged<T: Decodable>(_ type: T.Type, _ incoming: [String: Any], defaults: [String: Any]) -> T? {
    var merged = defaults
    for (k, v) in incoming {
        if let base = merged[k] as? [String: Any], let over = v as? [String: Any] {
            merged[k] = base.merging(over) { _, new in new }
        } else {
            merged[k] = v
        }
    }
    guard let data = try? JSONSerialization.data(withJSONObject: merged) else { return nil }
    return try? JSONDecoder().decode(T.self, from: data)
}

func encodeToDict<T: Encodable>(_ value: T) -> [String: Any] {
    guard let d = try? JSONEncoder().encode(value),
          let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return [:] }
    return o
}

public protocol RecordModel: Codable, Identifiable where ID == String {
    static var table: String { get }
    static var defaults: [String: Any] { get }
    var id: String { get set }
}

extension RecordModel {
    public static func from(_ r: Record) -> Self? {
        guard var v = decodeMerged(Self.self, r.data, defaults: defaults) else { return nil }
        v.id = r.id
        return v
    }
    /// The `data` object for storage/sync (the id lives on the record, not in data).
    public var dataDict: [String: Any] {
        var d = encodeToDict(self)
        d.removeValue(forKey: "id")
        return d
    }
}

// MARK: - Entities

public struct Semester: RecordModel, Hashable {
    public static let table = Tables.semesters
    public static let defaults: [String: Any] = ["id": "", "name": "", "is_expanded": true, "sort_order": 0]
    public var id: String
    public var name: String
    public var isExpanded: Bool
    public var sortOrder: Int
    enum CodingKeys: String, CodingKey { case id, name, isExpanded = "is_expanded", sortOrder = "sort_order" }
    public init(id: String = UUID().uuidString.lowercased(), name: String, isExpanded: Bool = true, sortOrder: Int = 0) {
        self.id = id; self.name = name; self.isExpanded = isExpanded; self.sortOrder = sortOrder
    }
}

public struct Course: RecordModel, Hashable {
    public static let table = Tables.courses
    public static let defaults: [String: Any] = ["id": "", "semester_id": "", "name": "", "color_hex": "#80CBC4", "is_visible": true, "sort_order": 0]
    public var id: String
    public var semesterId: String
    public var name: String
    public var colorHex: String
    public var isVisible: Bool
    public var sortOrder: Int
    enum CodingKeys: String, CodingKey {
        case id, name, semesterId = "semester_id", colorHex = "color_hex", isVisible = "is_visible", sortOrder = "sort_order"
    }
    public init(id: String = UUID().uuidString.lowercased(), semesterId: String, name: String, colorHex: String, isVisible: Bool = true, sortOrder: Int = 0) {
        self.id = id; self.semesterId = semesterId; self.name = name; self.colorHex = colorHex; self.isVisible = isVisible; self.sortOrder = sortOrder
    }
}

public enum StudyType: String, Codable, CaseIterable, Identifiable {
    case task, test, weekStudy = "week_study"
    public var id: String { rawValue }
    public var label: String { self == .task ? "Task" : self == .test ? "Test" : "Week Study" }
}

public enum Priority: String, Codable, CaseIterable, Comparable {
    case none, low, medium, high
    var rank: Int { Priority.allCases.firstIndex(of: self)! }
    public static func < (a: Priority, b: Priority) -> Bool { a.rank < b.rank }
}

public struct StudyTask: RecordModel, Hashable {
    public static let table = Tables.tasks
    public static let defaults: [String: Any] = [
        "id": "", "course_id": NSNull(), "title": "", "type": "task", "priority": "none",
        "estimated_pomodoros": 1, "completed_pomodoros": 0, "due_date": NSNull(), "is_completed": false,
        "completed_at": NSNull(), "is_someday": false, "notes": "", "sort_order": 0,
        "start_date": NSNull(), "subtasks": [Any](),
    ]
    public var id: String
    public var courseId: String?
    public var title: String
    public var type: StudyType
    public var priority: Priority
    public var estimatedPomodoros: Int
    public var completedPomodoros: Int
    public var dueDate: String?
    public var isCompleted: Bool
    public var completedAt: Int64?
    public var isSomeday: Bool
    public var notes: String
    public var sortOrder: Int
    /// First day of a multi-day item (YYYY-MM-DD); the item spans start…due on the calendar.
    public var startDate: String? = nil
    /// Step-by-step checklist under the item (e.g. the days of a study week).
    public var subtasks: [Subtask] = []
    enum CodingKeys: String, CodingKey {
        case id, title, type, priority, notes, subtasks
        case courseId = "course_id", estimatedPomodoros = "estimated_pomodoros", completedPomodoros = "completed_pomodoros"
        case dueDate = "due_date", isCompleted = "is_completed", completedAt = "completed_at", isSomeday = "is_someday", sortOrder = "sort_order"
        case startDate = "start_date"
    }
    public func encode(to e: Encoder) throws {
        // Always emit nulls explicitly so the other app sees cleared fields.
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(title, forKey: .title); try c.encode(type, forKey: .type)
        try c.encode(priority, forKey: .priority); try c.encode(notes, forKey: .notes)
        try c.encode(courseId, forKey: .courseId); try c.encode(estimatedPomodoros, forKey: .estimatedPomodoros)
        try c.encode(completedPomodoros, forKey: .completedPomodoros); try c.encode(dueDate, forKey: .dueDate)
        try c.encode(isCompleted, forKey: .isCompleted); try c.encode(completedAt, forKey: .completedAt)
        try c.encode(isSomeday, forKey: .isSomeday); try c.encode(sortOrder, forKey: .sortOrder)
        try c.encode(startDate, forKey: .startDate); try c.encode(subtasks, forKey: .subtasks)
    }
    public init(id: String = UUID().uuidString.lowercased(), courseId: String? = nil, title: String, type: StudyType = .task,
                priority: Priority = .none, estimatedPomodoros: Int = 1, dueDate: String? = nil, isSomeday: Bool = false, sortOrder: Int = 0) {
        self.id = id; self.courseId = courseId; self.title = title; self.type = type; self.priority = priority
        self.estimatedPomodoros = estimatedPomodoros; self.completedPomodoros = 0; self.dueDate = dueDate
        self.isCompleted = false; self.completedAt = nil; self.isSomeday = isSomeday; self.notes = ""; self.sortOrder = sortOrder
    }
    public var due: Date? { dueDate.flatMap { DateUtil.parseDay(String($0.prefix(10))) } }
    public var subtasksDone: Int { subtasks.filter(\.done).count }

    /// Days the item covers on the calendar: start…due when a start is set, a whole
    /// week (due…due+6) for Week Study items without one, otherwise just the due day.
    public var span: (start: Date, end: Date)? {
        guard let end = due else { return nil }
        if let s = startDate.flatMap({ DateUtil.parseDay(String($0.prefix(10))) }), s < end { return (s, end) }
        if type == .weekStudy, let e = DateUtil.cal.date(byAdding: .day, value: 6, to: end) { return (end, e) }
        return (end, end)
    }
    public var isMultiDay: Bool { span.map { $0.start != $0.end } ?? false }
}

public struct Subtask: Codable, Hashable, Identifiable {
    public var id: String
    public var title: String
    public var done: Bool
    public var due: String?
    public init(id: String = UUID().uuidString.lowercased(), title: String, done: Bool = false, due: String? = nil) {
        self.id = id; self.title = title; self.done = done; self.due = due
    }
    enum CodingKeys: String, CodingKey { case id, title, done, due }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString.lowercased()
        title = (try? c.decode(String.self, forKey: .title)) ?? ""
        done = (try? c.decode(Bool.self, forKey: .done)) ?? false
        due = try? c.decodeIfPresent(String.self, forKey: .due)
    }
    public func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(title, forKey: .title); try c.encode(done, forKey: .done); try c.encode(due, forKey: .due)
    }
}

public enum SessionMode: String, Codable { case pomodoro, shortBreak = "short_break", longBreak = "long_break" }

public struct FocusSession: RecordModel, Hashable {
    public static let table = Tables.focusSessions
    public static let defaults: [String: Any] = [
        "id": "", "task_id": NSNull(), "course_id": NSNull(), "mode": "pomodoro", "duration_seconds": 0,
        "started_at": 0, "ended_at": 0, "background_id": "",
    ]
    public var id: String
    public var taskId: String?
    public var courseId: String?
    public var mode: SessionMode
    public var durationSeconds: Int
    public var startedAt: Int64
    public var endedAt: Int64
    public var backgroundId: String
    enum CodingKeys: String, CodingKey {
        case id, mode, taskId = "task_id", courseId = "course_id", durationSeconds = "duration_seconds"
        case startedAt = "started_at", endedAt = "ended_at", backgroundId = "background_id"
    }
    public func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(taskId, forKey: .taskId); try c.encode(courseId, forKey: .courseId)
        try c.encode(mode, forKey: .mode); try c.encode(durationSeconds, forKey: .durationSeconds)
        try c.encode(startedAt, forKey: .startedAt); try c.encode(endedAt, forKey: .endedAt); try c.encode(backgroundId, forKey: .backgroundId)
    }
    public init(id: String = UUID().uuidString.lowercased(), taskId: String?, courseId: String?, mode: SessionMode,
                durationSeconds: Int, startedAt: Int64, endedAt: Int64, backgroundId: String) {
        self.id = id; self.taskId = taskId; self.courseId = courseId; self.mode = mode
        self.durationSeconds = durationSeconds; self.startedAt = startedAt; self.endedAt = endedAt; self.backgroundId = backgroundId
    }
}

public struct Settings: RecordModel, Equatable {
    public static let table = Tables.settings
    public static let defaults: [String: Any] = {
        var d = (try? JSONSerialization.jsonObject(with: Data(SharedData.defaults.utf8)) as? [String: Any]) ?? [:]
        d["id"] = "settings"
        return d
    }()
    public var id: String = "settings"
    public var playCompletionSound: Bool
    public var addNewTasksOnTop: Bool
    public var enableFocusRanking: Bool
    public var enableForest: Bool
    public var enableGroup: Bool
    public var pomodoroMinutes: Int
    public var shortBreakMinutes: Int
    public var longBreakMinutes: Int
    public var longBreakAfter: Int
    public var autoStartNextPomodoro: Bool
    public var autoStartBreak: Bool
    public var disableBreak: Bool
    public var alarmSound: String
    public var alarmVolume: Double
    public var whiteNoise: String
    public var whiteNoiseVolume: Double
    public var visibleSmartLists: [String: Bool]
    public var themeMode: String
    public var colorSource: String
    public var syncThemeGlobally: Bool
    public var rotateBackgroundEverySession: Bool
    public var selectedBackgroundId: String
    /// Sidebar drawn as a separate rounded glass panel instead of edge to edge.
    public var floatingSidebar: Bool
    enum CodingKeys: String, CodingKey {
        case id
        case playCompletionSound = "play_completion_sound", addNewTasksOnTop = "add_new_tasks_on_top"
        case enableFocusRanking = "enable_focus_ranking", enableForest = "enable_forest", enableGroup = "enable_group"
        case pomodoroMinutes = "pomodoro_minutes", shortBreakMinutes = "short_break_minutes", longBreakMinutes = "long_break_minutes"
        case longBreakAfter = "long_break_after", autoStartNextPomodoro = "auto_start_next_pomodoro", autoStartBreak = "auto_start_break"
        case disableBreak = "disable_break", alarmSound = "alarm_sound", alarmVolume = "alarm_volume", whiteNoise = "white_noise"
        case whiteNoiseVolume = "white_noise_volume", visibleSmartLists = "visible_smart_lists", themeMode = "theme_mode"
        case colorSource = "color_source", syncThemeGlobally = "sync_theme_globally"
        case rotateBackgroundEverySession = "rotate_background_every_session", selectedBackgroundId = "selected_background_id"
        case floatingSidebar = "floating_sidebar"
    }
    public static var standard: Settings { decodeMerged(Settings.self, [:], defaults: defaults)! }
    public func listVisible(_ key: String) -> Bool { visibleSmartLists[key] ?? false }
}

public struct Profile: RecordModel, Equatable {
    public static let table = Tables.profile
    public static let defaults: [String: Any] = ["id": "profile", "username": "", "avatar_jpeg_b64": "", "education": "", "degree_name": ""]
    public var id: String = "profile"
    public var username: String
    public var avatarJpegB64: String
    /// "high_school" | "college" | "" (not answered)
    public var education: String = ""
    public var degreeName: String = ""
    enum CodingKeys: String, CodingKey { case id, username, education, avatarJpegB64 = "avatar_jpeg_b64", degreeName = "degree_name" }
    public init(username: String = "", avatarJpegB64: String = "") { self.username = username; self.avatarJpegB64 = avatarJpegB64 }
    /// Line shown under the name, e.g. "College · Electrical Engineering".
    public var subtitle: String {
        switch education {
        case "high_school": return "High school student"
        case "college": return degreeName.trimmingCharacters(in: .whitespaces).isEmpty ? "College student" : "College · \(degreeName.trimmingCharacters(in: .whitespaces))"
        default: return ""
        }
    }
}

// MARK: - Dates

public enum DateUtil {
    static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
    public static func parseDay(_ s: String) -> Date? { dayFormatter.date(from: s) }
    public static func dayString(_ d: Date) -> String { dayFormatter.string(from: d) }
    public static func nowMs() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) }
    public static func date(ms: Int64) -> Date { Date(timeIntervalSince1970: Double(ms) / 1000) }
    public static var cal: Calendar { var c = Calendar(identifier: .gregorian); c.firstWeekday = 1; return c }
}
