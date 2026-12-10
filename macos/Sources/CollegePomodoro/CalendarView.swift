import PomodoroCore
import SwiftUI

struct CalendarView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.md) var md
    @State private var month = DateUtil.cal.date(from: DateUtil.cal.dateComponents([.year, .month], from: Date()))!
    @State private var filter = "all"

    var days: [Date] {
        let cal = DateUtil.cal
        let lead = cal.component(.weekday, from: month) - 1
        let start = cal.date(byAdding: .day, value: -lead, to: month)!
        return (0..<42).map { cal.date(byAdding: .day, value: $0, to: start)! }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Text(month.formatted(.dateTime.month(.wide).year())).font(.system(size: 28, weight: .semibold)).foregroundStyle(md.onSurface)
                Spacer()
                ForEach([("all", "All"), ("test", "Tests"), ("week_study", "Week Study"), ("task", "Tasks")], id: \.0) { f in
                    Chip(title: f.1, selected: filter == f.0) { filter = f.0 }
                }
                HStack(spacing: 0) {
                    IconButton(icon: "chevron.left", label: "Previous month") { shift(-1) }
                    Button("Today") { month = DateUtil.cal.date(from: DateUtil.cal.dateComponents([.year, .month], from: Date()))! }
                        .buttonStyle(.plain).font(.system(size: 13, weight: .medium)).padding(.horizontal, 8)
                    IconButton(icon: "chevron.right", label: "Next month") { shift(1) }
                }
                .padding(.horizontal, 4).frame(height: 38)
                .foregroundStyle(md.onSecondaryContainer)
                .background(md.secondaryContainer, in: Capsule())
            }
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    ForEach(["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"], id: \.self) { d in
                        Text(d).font(.system(size: 12, weight: .medium)).foregroundStyle(md.onSurfaceVariant).frame(maxWidth: .infinity).frame(height: 32)
                    }
                }
                Rectangle().fill(md.outlineVariant).frame(height: 1)
                GeometryReader { geo in
                    let h = geo.size.height / 6
                    VStack(spacing: 0) {
                        ForEach(0..<6, id: \.self) { row in
                            HStack(spacing: 0) {
                                ForEach(0..<7, id: \.self) { col in
                                    DayCell(day: days[row * 7 + col], month: month, filter: filter)
                                        .frame(maxWidth: .infinity).frame(height: h)
                                    if col < 6 { Rectangle().fill(md.outlineVariant).frame(width: 1) }
                                }
                            }
                            if row < 5 { Rectangle().fill(md.outlineVariant).frame(height: 1) }
                        }
                    }
                }
            }
            .background(md.surface.opacity(0.55), in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        }
        .padding(.horizontal, 28).padding(.vertical, 20).padding(.bottom, 64)
    }

    func shift(_ n: Int) { month = DateUtil.cal.date(byAdding: .month, value: n, to: month)! }
}

struct DayCell: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.md) var md
    let day: Date
    let month: Date
    let filter: String
    @State private var hover = false
    @State private var adding = false

    var body: some View {
        let cal = DateUtil.cal
        let inMonth = cal.isDate(day, equalTo: month, toGranularity: .month)
        let today = cal.isDateInToday(day)
        let key = DateUtil.dayString(day)
        let events = model.lib.tasks.filter { ($0.dueDate?.prefix(10)).map(String.init) == key && (filter == "all" || $0.type.rawValue == filter) && $0.courseId.map { id in model.lib.course(id)?.isVisible ?? true } ?? true }
            .sorted { ($0.isCompleted ? 1 : 0, $0.sortOrder) < ($1.isCompleted ? 1 : 0, $1.sortOrder) }
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text("\(cal.component(.day, from: day))")
                    .font(.system(size: 12, weight: today ? .bold : .regular)).monospacedDigit()
                    .foregroundStyle(today ? md.onPrimary : (inMonth ? md.onSurface : md.onSurfaceVariant.opacity(0.5)))
                    .frame(width: 24, height: 24)
                    .background(today ? md.primary : .clear, in: Circle())
                Spacer()
                if hover {
                    IconButton(icon: "plus", label: "Add on this day", size: 22, tint: md.primary) { adding = true }
                        .popover(isPresented: $adding) { CalendarQuickAdd(day: key) { adding = false }.environment(\.md, md) }
                }
            }
            ForEach(events.prefix(3)) { t in EventChip(task: t) }
            if events.count > 3 { Text("+\(events.count - 3) more").font(.system(size: 10)).foregroundStyle(md.onSurfaceVariant).padding(.leading, 4) }
            Spacer(minLength: 0)
        }
        .padding(4)
        .background(hover ? md.onSurface.opacity(0.03) : .clear)
        .contentShape(Rectangle())
        .onHover { hover = $0 }
    }
}

struct EventChip: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.md) var md
    let task: StudyTask
    @State private var open = false
    var body: some View {
        let course = model.lib.course(task.courseId)
        let color = course.map { Color(hex: $0.colorHex) } ?? md.primary
        Button { open = true } label: {
            Text(label(course)).font(.system(size: 10.5, weight: .medium)).lineLimit(1).strikethrough(task.isCompleted)
                .foregroundStyle(md.onSurface.opacity(task.isCompleted ? 0.5 : 1))
                .padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: 18, alignment: .leading)
                .background(color.opacity(md.dark ? 0.28 : 0.35), in: RoundedRectangle(cornerRadius: 5))
                .overlay(alignment: .leading) { RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 3) }
        }
        .buttonStyle(.plain)
        .popover(isPresented: $open) { EventDetail(task: task) { open = false }.environmentObject(model).environment(\.md, md) }
    }
    func label(_ c: Course?) -> String {
        let name = c.map { "\($0.name) • " } ?? ""
        return task.type == .task ? "\(name)\(task.title)" : "\(name)\(task.type.label): \(task.title)"
    }
}

struct EventDetail: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.md) var md
    @State var task: StudyTask
    let done: () -> Void
    @State private var date = Date()
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Title", text: $task.title).textFieldStyle(.roundedBorder).frame(width: 300)
            Segmented(options: StudyType.allCases.map { ($0, $0.label) }, selection: $task.type)
            CoursePicker(courseId: $task.courseId)
            Stepper("Estimated Pomodoros: \(task.estimatedPomodoros)", value: $task.estimatedPomodoros, in: 1...40)
            DatePicker("Date", selection: $date, displayedComponents: .date)
            HStack {
                IconButton(icon: "trash", label: "Delete") { model.delete(task); done() }
                IconButton(icon: task.isCompleted ? "arrow.uturn.backward" : "checkmark", label: task.isCompleted ? "Mark not done" : "Mark done") { model.toggleComplete(task); done() }
                Spacer()
                PillButton(title: "Start Focus", icon: "play.fill", kind: .tonal) { save(); model.focus(on: task); model.selection = "focus"; done() }
                PillButton(title: "Save") { save(); done() }
            }
        }
        .padding(16).background(md.surfaceHigh)
        .onAppear { date = task.due ?? Date() }
    }
    func save() { task.dueDate = DateUtil.dayString(date); model.save(task) }
}

struct CoursePicker: View {
    @EnvironmentObject var model: AppModel
    @Binding var courseId: String?
    var body: some View {
        Picker("Course", selection: $courseId) {
            Text("No course").tag(String?.none)
            ForEach(model.lib.semesters) { s in
                Section(s.name) { ForEach(model.lib.courses.filter { $0.semesterId == s.id }) { c in Text(c.name).tag(Optional(c.id)) } }
            }
        }
    }
}

/// The calendar's `+` popover: Title, Test | Week Study | Task, Course, Estimated Pomodoros.
struct CalendarQuickAdd: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.md) var md
    let day: String
    let done: () -> Void
    @State private var title = ""
    @State private var type: StudyType = .test
    @State private var courseId: String?
    @State private var pomodoros = 1
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Add to \(DateUtil.parseDay(day)?.formatted(.dateTime.weekday(.wide).month().day()) ?? day)").font(.headline)
            TextField("Title", text: $title).textFieldStyle(.roundedBorder).frame(width: 300).onSubmit(add)
            Segmented(options: [(StudyType.test, "Test"), (.weekStudy, "Week Study"), (.task, "Task")], selection: $type)
            CoursePicker(courseId: $courseId)
            HStack {
                Text("Estimated Pomodoros")
                Spacer()
                IconButton(icon: "minus", label: "Fewer", size: 26) { pomodoros = max(1, pomodoros - 1) }
                Text("\(pomodoros)").monospacedDigit().frame(width: 24)
                IconButton(icon: "plus", label: "More", size: 26) { pomodoros = min(40, pomodoros + 1) }
            }
            HStack { Spacer(); PillButton(title: "Cancel", kind: .text, action: done); PillButton(title: "Add", action: add) }
        }
        .padding(16).background(md.surfaceHigh)
        .onAppear { courseId = model.lib.courses.first?.id }
    }
    func add() {
        model.addTask(title: title, type: type, pomodoros: pomodoros, courseId: courseId, due: day)
        done()
    }
}
