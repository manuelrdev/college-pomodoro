import Foundation

/// Syllabus import: reads the "college-pomodoro-syllabus" JSON an AI produces from a
/// syllabus PDF (see shared/syllabus-prompt.md) and adds the semester, courses and every
/// assignment / exam / quiz as tasks. Re-importing the same file adds nothing.
/// Mirrors windows/src/syllabus.rs.
public enum SyllabusImport {
    public static var prompt: String { SharedData.syllabusPrompt }
    static let colors = ["#80CBC4", "#F48FB1", "#90CAF9", "#FFCC80", "#A5D6A7", "#CE93D8", "#EF9A9A", "#B0BEC5", "#FFF59D", "#80DEEA"]

    public struct Summary: Equatable {
        public var semester = ""
        public var coursesCreated = 0, coursesMatched = 0, tasksAdded = 0, duplicates = 0, undated = 0
        /// Existing items that gained subtasks or a start date from this file.
        public var updated = 0
        public var message: String {
            var s = "Imported \(tasksAdded) item\(tasksAdded == 1 ? "" : "s") into \(semester)"
            let courses = coursesCreated + coursesMatched
            s += " (\(courses) course\(courses == 1 ? "" : "s")"
            if coursesCreated > 0 { s += ", \(coursesCreated) new" }
            s += ")."
            if updated > 0 { s += " \(updated) existing item\(updated == 1 ? "" : "s") got new subtasks or dates." }
            if duplicates > 0 { s += " \(duplicates) already there, skipped." }
            if undated > 0 { s += " \(undated) without a date went to Someday." }
            return s
        }
    }

    public struct ImportError: LocalizedError {
        public let errorDescription: String?
        init(_ m: String) { errorDescription = m }
    }

    /// Accepts the bare JSON or a whole AI answer (code fences / text around it).
    public static func parse(_ text: String) throws -> [String: Any] {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\u{feff}", with: "")
        func decode(_ s: Substring) -> [String: Any]? {
            (try? JSONSerialization.jsonObject(with: Data(s.utf8))) as? [String: Any]
        }
        var obj = decode(Substring(t))
        if obj == nil {
            guard let a = t.firstIndex(of: "{"), let b = t.lastIndex(of: "}"), a < b else {
                throw ImportError("This file doesn't contain JSON. Save only the JSON block the AI produced.")
            }
            obj = decode(t[a...b])
            if obj == nil { throw ImportError("The JSON in this file isn't valid. Ask the AI to output valid JSON only.") }
        }
        guard let v = obj, v["courses"] is [Any] else {
            throw ImportError("This isn't a College Pomodoro syllabus file: it has no \"courses\" list.")
        }
        if let f = v["format"] as? String, f != "college-pomodoro-syllabus" { throw ImportError("Unknown file format \"\(f)\".") }
        return v
    }

    static func str(_ d: [String: Any], _ k: String) -> String { ((d[k] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }

    static func type(_ k: String) -> StudyType {
        switch k.lowercased() { case "exam", "midterm", "final", "quiz", "test": return .test; case "study": return .weekStudy; default: return .task }
    }
    static func defaultPomodoros(_ k: String) -> Int {
        switch k.lowercased() { case "final": return 5; case "exam", "midterm", "paper", "project": return 4; case "lab", "presentation": return 3; case "reading": return 1; default: return 2 }
    }
    static func defaultPriority(_ k: String) -> Priority {
        switch k.lowercased() { case "exam", "midterm", "final": return .high; case "reading", "other": return .low; default: return .medium }
    }
    static func validDay(_ s: String) -> String? {
        guard let d = DateUtil.parseDay(String(s.prefix(10))) else { return nil }
        return DateUtil.dayString(d)
    }
    static func validHex(_ s: String) -> String? {
        s.count == 7 && s.hasPrefix("#") && s.dropFirst().allSatisfy(\.isHexDigit) ? s.uppercased() : nil
    }

    static func subtasks(_ it: [String: Any]) -> [Subtask] {
        (it["subtasks"] as? [Any] ?? []).compactMap { x in
            if let t = x as? String {
                let t = t.trimmingCharacters(in: .whitespacesAndNewlines)
                return t.isEmpty ? nil : Subtask(title: t)
            }
            guard let d = x as? [String: Any] else { return nil }
            let t = str(d, "title")
            return t.isEmpty ? nil : Subtask(title: String(t.prefix(160)), due: validDay(str(d, "due")))
        }
    }

    @discardableResult
    public static func apply(_ v: [String: Any], to store: Store) -> Summary {
        let semesters = store.all(Semester.self), courses = store.all(Course.self), tasks = store.all(StudyTask.self)
        var sum = Summary()
        sum.semester = str(v, "semester").isEmpty ? "Imported" : str(v, "semester")
        let semId: String
        if let s = semesters.first(where: { $0.name.caseInsensitiveCompare(sum.semester) == .orderedSame }) {
            semId = s.id
        } else {
            let s = Semester(name: sum.semester, sortOrder: (semesters.map(\.sortOrder).max() ?? 0) + 1)
            store.save(s); semId = s.id
        }
        var courseCount = courses.count
        var courseOrder = courses.map(\.sortOrder).max() ?? 0
        var taskOrder = tasks.map(\.sortOrder).max() ?? 0

        for c in (v["courses"] as? [Any] ?? []).compactMap({ $0 as? [String: Any] }) {
            let name = str(c, "name")
            if name.isEmpty { continue }
            let courseId: String
            if let e = courses.first(where: { $0.semesterId == semId && $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
                courseId = e.id; sum.coursesMatched += 1
            } else {
                courseOrder += 1
                let color = validHex(str(c, "color")) ?? colors[courseCount % colors.count]
                courseCount += 1
                let nc = Course(semesterId: semId, name: name, colorHex: color, sortOrder: courseOrder)
                store.save(nc); courseId = nc.id; sum.coursesCreated += 1
            }
            var seen = Set<String>()
            let existing = tasks.filter { $0.courseId == courseId }
            let code = str(c, "code")
            for it in (c["items"] as? [Any] ?? []).compactMap({ $0 as? [String: Any] }) {
                let title = str(it, "title")
                if title.isEmpty { continue }
                let kind = str(it, "kind")
                let due = validDay(str(it, "due"))
                let start = validDay(str(it, "start")).flatMap { st in due.flatMap { st < $0 ? st : nil } }
                let subs = subtasks(it)
                let key = "\(title.lowercased())|\(due ?? "")"
                guard seen.insert(key).inserted else { sum.duplicates += 1; continue }
                if var old = existing.first(where: { "\($0.title.lowercased())|\($0.dueDate ?? "")" == key }) {
                    // Already imported: add what the new file knows that the item doesn't.
                    var changed = false
                    if old.startDate == nil, let start { old.startDate = start; changed = true }
                    for st in subs where !old.subtasks.contains(where: { $0.title.caseInsensitiveCompare(st.title) == .orderedSame }) {
                        old.subtasks.append(st); changed = true
                    }
                    if changed { store.save(old); sum.updated += 1 } else { sum.duplicates += 1 }
                    continue
                }
                var notes: [String] = []
                if !str(it, "time").isEmpty { notes.append("At \(str(it, "time")).") }
                if !str(it, "notes").isEmpty { notes.append(str(it, "notes")) }
                if !code.isEmpty { notes.append("(\(code))") }
                if due == nil { sum.undated += 1 }
                taskOrder += 1
                let pom = (it["pomodoros"] as? NSNumber)?.intValue ?? defaultPomodoros(kind)
                var t = StudyTask(courseId: courseId, title: String(title.prefix(120)), type: type(kind),
                                  priority: Priority(rawValue: str(it, "priority").lowercased()) ?? defaultPriority(kind),
                                  estimatedPomodoros: min(5, max(1, pom)), dueDate: due, isSomeday: due == nil, sortOrder: taskOrder)
                t.notes = notes.joined(separator: " ")
                t.startDate = start
                t.subtasks = subs
                store.save(t)
                sum.tasksAdded += 1
            }
        }
        return sum
    }
}
