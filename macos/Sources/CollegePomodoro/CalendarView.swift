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
                    let w = geo.size.width / 7
                    VStack(spacing: 0) {
                        ForEach(0..<6, id: \.self) { row in
                            let bars = weekBars(row)
                            // Lanes that fit under the day number; the rest count toward "+N more".
                            let cap = max(1, min(4, Int((h - 30) / 21)))
                            let lanes = min(cap, (bars.map(\.lane).max() ?? -1) + 1)
                            ZStack(alignment: .topLeading) {
                                HStack(spacing: 0) {
                                    ForEach(0..<7, id: \.self) { col in
                                        DayCell(day: days[row * 7 + col], month: month, filter: filter, reserved: lanes, capacity: cap,
                                                hiddenBars: bars.filter { $0.lane >= cap && $0.startCol <= col && $0.endCol >= col }.map(\.task))
                                            .frame(maxWidth: .infinity).frame(height: h)
                                        if col < 6 { Rectangle().fill(md.outlineVariant).frame(width: 1) }
                                    }
                                }
                                // Multi-day items (study weeks): one bar across every day they cover.
                                ForEach(bars.filter { $0.lane < cap }) { b in
                                    EventChip(task: b.task, continuesLeft: b.cutLeft, continuesRight: b.cutRight)
                                        .frame(width: CGFloat(b.endCol - b.startCol + 1) * w - 8, alignment: .leading)
                                        .offset(x: CGFloat(b.startCol) * w + 4, y: 30 + CGFloat(b.lane) * 21)
                                }
                            }
                            .frame(height: h).clipped()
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

    struct Bar: Identifiable {
        let task: StudyTask
        let startCol: Int, endCol: Int, lane: Int
        let cutLeft: Bool, cutRight: Bool
        var id: String { task.id }
    }

    /// Multi-day items overlapping week `row`, packed into lanes so bars never overlap.
    func weekBars(_ row: Int) -> [Bar] {
        let cal = DateUtil.cal
        let first = days[row * 7], last = days[row * 7 + 6]
        let items = model.lib.tasks.filter { t in
            t.isMultiDay && (filter == "all" || t.type.rawValue == filter)
                && (t.courseId.map { model.lib.course($0)?.isVisible ?? true } ?? true)
                && t.span.map { $0.start <= last && $0.end >= first } == true
        }
        .sorted { ($0.span!.start, $0.sortOrder) < ($1.span!.start, $1.sortOrder) }
        var laneEnds: [Int] = []
        var out: [Bar] = []
        for t in items {
            let sp = t.span!
            let sc = max(0, cal.dateComponents([.day], from: first, to: sp.start).day ?? 0)
            let ec = min(6, cal.dateComponents([.day], from: first, to: sp.end).day ?? 6)
            var lane = laneEnds.firstIndex { $0 < sc } ?? laneEnds.count
            if lane == laneEnds.count { laneEnds.append(ec) } else { laneEnds[lane] = ec }
            lane = min(lane, laneEnds.count - 1)
            out.append(Bar(task: t, startCol: sc, endCol: ec, lane: lane, cutLeft: sp.start < first, cutRight: sp.end > last))
        }
        return out
    }
}

struct DayCell: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.md) var md
    let day: Date
    let month: Date
    let filter: String
    var reserved: Int = 0
    var capacity: Int = 3
    var hiddenBars: [StudyTask] = []
    @State private var hover = false
    @State private var adding = false
    @State private var showAll = false

    var body: some View {
        let cal = DateUtil.cal
        let inMonth = cal.isDate(day, equalTo: month, toGranularity: .month)
        let today = cal.isDateInToday(day)
        let key = DateUtil.dayString(day)
        let events = model.lib.tasks.filter { !$0.isMultiDay && ($0.dueDate?.prefix(10)).map(String.init) == key && (filter == "all" || $0.type.rawValue == filter) && $0.courseId.map { id in model.lib.course(id)?.isVisible ?? true } ?? true }
            .sorted { ($0.isCompleted ? 1 : 0, $0.sortOrder) < ($1.isCompleted ? 1 : 0, $1.sortOrder) }
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text("\(cal.component(.day, from: day))")
                    .font(.system(size: 12, weight: today ? .bold : .regular)).monospacedDigit()
                    .foregroundStyle(today ? md.onPrimary : (inMonth ? md.onSurface : md.onSurfaceVariant.opacity(0.5)))
                    .frame(width: 24, height: 24)
                    .background(today ? md.primary : .clear, in: Circle())
                Spacer(minLength: 2)
                let room = max(0, capacity - reserved)
                let hidden = hiddenBars.count + max(0, events.count - room)
                if hidden > 0 {
                    Button("+\(hidden) more") { showAll = true }
                        .buttonStyle(.plain).font(.system(size: 10, weight: .medium)).foregroundStyle(md.onSurfaceVariant).lineLimit(1)
                        .popover(isPresented: $showAll) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(day.formatted(.dateTime.weekday(.wide).month(.wide).day())).font(.headline).padding(.bottom, 4)
                                ForEach(hiddenBars + Array(events.dropFirst(room))) { t in EventChip(task: t) }
                            }
                            .padding(14).frame(width: 300)
                            .environmentObject(model).environment(\.md, md)
                        }
                }
                if hover {
                    IconButton(icon: "plus", label: "Add on this day", size: 22, tint: md.primary) { adding = true }
                        .popover(isPresented: $adding) { CalendarQuickAdd(day: key) { adding = false }.environment(\.md, md) }
                }
            }
            if reserved > 0 { Color.clear.frame(height: CGFloat(reserved) * 21 - 3) }
            ForEach(events.prefix(max(0, capacity - reserved))) { t in EventChip(task: t) }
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
    var continuesLeft = false
    var continuesRight = false
    @State private var open = false
    var body: some View {
        let course = model.lib.course(task.courseId)
        let color = course.map { Color(hex: $0.colorHex) } ?? md.primary
        Button {
            // Items with a course open in their course list (expanded); changes happen there.
            if let c = task.courseId, model.lib.course(c) != nil {
                if !task.subtasks.isEmpty { model.expandedTasks.insert(task.id) }
                model.selection = "course:\(c)"
            } else { open = true }
        } label: {
            HStack(spacing: 6) {
                if continuesLeft { Image(systemName: "chevron.left").font(.system(size: 8, weight: .bold)) }
                Text(label(course)).lineLimit(1).strikethrough(task.isCompleted)
                Spacer(minLength: 0)
                if !task.subtasks.isEmpty {
                    Text("\(task.subtasksDone)/\(task.subtasks.count)").monospacedDigit().opacity(0.8)
                }
                if continuesRight { Image(systemName: "chevron.right").font(.system(size: 8, weight: .bold)) }
            }
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(md.onSurface.opacity(task.isCompleted ? 0.5 : 1))
            .padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: 18, alignment: .leading)
            .background(color.opacity(md.dark ? 0.28 : 0.35), in: RoundedRectangle(cornerRadius: 5))
            .overlay(alignment: .leading) { if !continuesLeft { RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 3) } }
        }
        .buttonStyle(.plain)
        .help(task.courseId == nil ? "Edit" : "Open in its course")
        .popover(isPresented: $open) { EventDetail(task: task) { open = false }.environmentObject(model).environment(\.md, md) }
    }
    func label(_ c: Course?) -> String {
        let name = c.map { "\($0.name) • " } ?? ""
        return task.type == .task || task.isMultiDay ? "\(name)\(task.title)" : "\(name)\(task.type.label): \(task.title)"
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
