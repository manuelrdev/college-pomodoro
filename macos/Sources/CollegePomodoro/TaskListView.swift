import PomodoroCore
import SwiftUI

enum SortKey: String, CaseIterable { case dueDate = "Due Date", priority = "Priority", course = "Course", studyType = "Study Type" }

struct TaskListView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.md) var md
    let key: String
    @State private var sort: SortKey = .dueDate
    @State private var editing: StudyTask?

    var title: String {
        if let c = model.lib.course(key.hasPrefix("course:") ? String(key.dropFirst(7)) : nil) { return c.name }
        return smartLists.first { $0.key == key }?.title ?? "Tasks"
    }

    var body: some View {
        let tasks = sorted(model.lib.list(key, query: model.search))
        let m = model.lib.metrics(key)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                SummaryCard(metrics: m)
                QuickAddBar(listKey: key)
                if tasks.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "checkmark.seal").font(.system(size: 36)).foregroundStyle(md.primary)
                        Text(model.search.isEmpty ? "Nothing here. Add a study task above." : "No tasks match “\(model.search)”.")
                            .foregroundStyle(md.onSurfaceVariant)
                    }.frame(maxWidth: .infinity).padding(.top, 48)
                }
                ForEach(groups(tasks), id: \.0) { g in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            Circle().fill(g.1.map { Color(hex: $0.colorHex) } ?? md.outline).frame(width: 8, height: 8)
                            Text(g.1?.name ?? "No course").font(.system(size: 12, weight: .semibold)).foregroundStyle(md.onSurfaceVariant)
                            Text("\(g.2.count)").font(.system(size: 11)).foregroundStyle(md.onSurfaceVariant.opacity(0.7))
                        }.padding(.leading, 6)
                        VStack(spacing: 4) {
                            ForEach(g.2) { t in TaskRow(task: t) { editing = t } }
                        }
                    }
                }
            }
            .padding(.horizontal, 28).padding(.top, 20).padding(.bottom, 100)
            .frame(maxWidth: 980)
            .frame(maxWidth: .infinity)
        }
        .sheet(item: $editing) { t in TaskEditor(task: t).environmentObject(model).environment(\.md, md) }
    }

    var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.system(size: 28, weight: .semibold)).foregroundStyle(md.onSurface)
            if let c = model.lib.course(key.hasPrefix("course:") ? String(key.dropFirst(7)) : nil),
               let s = model.lib.semesters.first(where: { $0.id == c.semesterId }) {
                Text(s.name).font(.system(size: 12, weight: .medium)).padding(.horizontal, 10).padding(.vertical, 4)
                    .foregroundStyle(md.onSecondaryContainer).background(md.secondaryContainer, in: Capsule())
            }
            Spacer()
            Menu {
                ForEach(SortKey.allCases, id: \.self) { s in Button { sort = s } label: { Text(s == sort ? "✓ \(s.rawValue)" : s.rawValue) } }
            } label: {
                Label("Sort: \(sort.rawValue)", systemImage: "arrow.up.arrow.down")
            }
            .menuStyle(.borderlessButton).fixedSize().foregroundStyle(md.onSurfaceVariant)
        }
    }

    func sorted(_ ts: [StudyTask]) -> [StudyTask] {
        ts.sorted { a, b in
            switch sort {
            case .dueDate: return (a.dueDate ?? "9999", a.sortOrder) < (b.dueDate ?? "9999", b.sortOrder)
            case .priority: return (b.priority.rawValue == a.priority.rawValue) ? a.sortOrder < b.sortOrder : a.priority > b.priority
            case .course: return (model.lib.course(a.courseId)?.name ?? "~", a.sortOrder) < (model.lib.course(b.courseId)?.name ?? "~", b.sortOrder)
            case .studyType: return (a.type.rawValue, a.sortOrder) < (b.type.rawValue, b.sortOrder)
            }
        }
    }

    /// Grouped by course, in sidebar order; tasks keep the chosen sort inside each group.
    func groups(_ ts: [StudyTask]) -> [(String, Course?, [StudyTask])] {
        var out: [(String, Course?, [StudyTask])] = []
        for c in model.lib.courses {
            let g = ts.filter { $0.courseId == c.id }
            if !g.isEmpty { out.append((c.id, c, g)) }
        }
        let loose = ts.filter { model.lib.course($0.courseId) == nil }
        if !loose.isEmpty { out.append(("none", nil, loose)) }
        return out
    }
}

struct SummaryCard: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.md) var md
    let metrics: (Int, Int, Int, Int)
    var body: some View {
        HStack(spacing: 0) {
            metric(Fmt.minutes(metrics.0), "Estimated Time")
            divider
            metric("\(metrics.1)", "Tasks Left")
            divider
            metric(Fmt.minutes(metrics.2 / 60), "Elapsed Time")
            divider
            metric("\(metrics.3)", "Completed")
        }
        .padding(.vertical, 18)
        .background(md.surface.opacity(0.55), in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }
    var divider: some View { Rectangle().fill(md.outlineVariant).frame(width: 1, height: 36) }
    func metric(_ v: String, _ l: String) -> some View {
        VStack(spacing: 4) {
            Text(v).font(.system(size: 24, weight: .semibold)).monospacedDigit().foregroundStyle(md.primary)
            Text(l).font(.system(size: 12)).foregroundStyle(md.onSurfaceVariant)
        }.frame(maxWidth: .infinity)
    }
}

struct QuickAddBar: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.md) var md
    let listKey: String
    @State private var text = ""
    @State private var type: StudyType = .task
    @State private var pomodoros = 1
    @State private var courseId: String?
    @State private var due: String?
    @State private var pickDate = false
    @State private var date = Date()
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "plus").foregroundStyle(md.primary)
            TextField("Add a study task, press Enter to save...", text: $text)
                .textFieldStyle(.plain).focused($focused).onSubmit(add)
            Menu {
                ForEach(StudyType.allCases) { t in Button(t.label) { type = t } }
            } label: { Text(type.label) }
                .menuStyle(.borderlessButton).fixedSize()
            HStack(spacing: 1) {
                ForEach(1...5, id: \.self) { n in
                    Button { pomodoros = n } label: {
                        Image(systemName: n <= pomodoros ? "circle.fill" : "circle")
                            .font(.system(size: 10)).foregroundStyle(n <= pomodoros ? Color(hex: "#E57373") : md.outline)
                            .frame(width: 14, height: 20).contentShape(Rectangle())
                    }.buttonStyle(.plain).help("\(n) pomodoro\(n == 1 ? "" : "s")")
                }
            }
            Menu {
                Button("No course") { courseId = nil }
                ForEach(model.lib.semesters) { s in
                    Section(s.name) {
                        ForEach(model.lib.courses.filter { $0.semesterId == s.id }) { c in Button(c.name) { courseId = c.id } }
                    }
                }
            } label: { Text(model.lib.course(courseId)?.name ?? "Course") }
                .menuStyle(.borderlessButton).fixedSize()
            Menu {
                Button("Today") { due = DateUtil.dayString(Date()) }
                Button("Tomorrow") { due = DateUtil.dayString(Date().addingTimeInterval(86400)) }
                Button("Pick a date…") { pickDate = true }
                Button("No date") { due = nil }
            } label: { Text(due.flatMap(DateUtil.parseDay).map { $0.formatted(.dateTime.month(.abbreviated).day()) } ?? "Due") }
                .menuStyle(.borderlessButton).fixedSize()
                .popover(isPresented: $pickDate) {
                    DatePicker("Due", selection: $date, displayedComponents: .date).datePickerStyle(.graphical).labelsHidden()
                        .padding().onChange(of: date) { _, d in due = DateUtil.dayString(d); pickDate = false }
                }
        }
        .font(.system(size: 13))
        .foregroundStyle(md.onSurface)
        .padding(.horizontal, 16).frame(height: 48)
        .background(md.surface.opacity(0.65), in: RoundedRectangle(cornerRadius: Radius.row, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.row).stroke(focused ? md.primary : .clear, lineWidth: 1.5))
        .onAppear(perform: defaults)
        .onChange(of: listKey) { _, _ in defaults() }
    }

    func defaults() {
        courseId = listKey.hasPrefix("course:") ? String(listKey.dropFirst(7)) : nil
        switch listKey {
        case "today", "this_week", "next_7_days", "planned": due = DateUtil.dayString(Date())
        case "tomorrow": due = DateUtil.dayString(Date().addingTimeInterval(86400))
        default: due = listKey.hasPrefix("course:") ? DateUtil.dayString(Date()) : nil
        }
        if listKey == "events" { type = .test }
    }

    func add() {
        let p: Priority = listKey == "high_priority" ? .high : listKey == "medium_priority" ? .medium : listKey == "low_priority" ? .low : .none
        model.addTask(title: text, type: type, pomodoros: pomodoros, courseId: courseId, due: due, someday: listKey == "someday", priority: p)
        text = ""
        pomodoros = 1
    }
}

struct TaskRow: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.md) var md
    let task: StudyTask
    let edit: () -> Void
    @State private var hover = false
    var expanded: Bool { model.expandedTasks.contains(task.id) }
    var body: some View {
        let course = model.lib.course(task.courseId)
        let color = course.map { Color(hex: $0.colorHex) } ?? priorityColor
        let active = model.activeTaskId == task.id
        let hasSubs = !task.subtasks.isEmpty
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                CircleCheck(done: task.isCompleted, color: color) { model.toggleComplete(task) }
                IconButton(icon: active && model.status == .running ? "pause.fill" : "play.fill", label: "Start a Pomodoro for this task", size: 28, tint: md.primary) {
                    if active && model.status == .running { model.pauseTimer() } else { model.focus(on: task); }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(task.title).strikethrough(task.isCompleted).foregroundStyle(task.isCompleted ? md.onSurfaceVariant : md.onSurface).lineLimit(1)
                    if task.type != .task || task.priority != .none || hasSubs {
                        HStack(spacing: 6) {
                            if task.type != .task { Text(task.type.label) }
                            if task.priority != .none { Label(task.priority.rawValue.capitalized, systemImage: "flag.fill").labelStyle(.titleAndIcon) }
                            if hasSubs {
                                Label("\(task.subtasksDone)/\(task.subtasks.count) steps", systemImage: "checklist")
                                    .foregroundStyle(task.subtasksDone == task.subtasks.count ? md.primary : md.onSurfaceVariant)
                            }
                        }.font(.system(size: 11)).foregroundStyle(md.onSurfaceVariant)
                    }
                }
                Spacer()
                if hasSubs {
                    Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold)).foregroundStyle(md.onSurfaceVariant)
                        .rotationEffect(.degrees(expanded ? 180 : 0))
                }
                if hover || expanded {
                    IconButton(icon: "pencil", label: "Edit study item", size: 26, action: edit)
                }
                HStack(spacing: 3) {
                    Image(systemName: "timer").font(.system(size: 10))
                    Text("\(task.completedPomodoros)/\(task.estimatedPomodoros) Pomodoros")
                }.font(.system(size: 11)).monospacedDigit().foregroundStyle(md.onSurfaceVariant)
                if let d = rangeLabel {
                    Text(d).font(.system(size: 11, weight: .medium))
                        .foregroundStyle(isOverdue ? md.error : md.onSurfaceVariant).frame(minWidth: 60, alignment: .trailing)
                }
            }
            .padding(.horizontal, 12).frame(height: task.type != .task || task.priority != .none || hasSubs ? 54 : 46)
            .contentShape(Rectangle())
            .onTapGesture {
                if hasSubs {
                    withAnimation(.smooth(duration: 0.3)) {
                        if expanded { model.expandedTasks.remove(task.id) } else { model.expandedTasks.insert(task.id) }
                    }
                } else { edit() }
            }
            if hasSubs && expanded {
                SubtaskChecklist(task: task, tint: color)
                    .padding(.leading, 56).padding(.trailing, 14).padding(.bottom, 10)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .background(active ? md.secondaryContainer.opacity(0.6) : (hover ? md.surfaceHigh.opacity(0.8) : md.surface.opacity(0.65)), in: RoundedRectangle(cornerRadius: Radius.row, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: Radius.row, style: .continuous))
        .onHover { hover = $0 }
        .contextMenu {
            Button("Edit…", action: edit)
            Button("Start Focus") { model.focus(on: task); model.selection = "focus" }
            Button("Delete", role: .destructive) { model.delete(task) }
        }
    }
    var rangeLabel: String? {
        guard let span = task.span, task.isMultiDay else { return dueLabel(task) }
        let f = Date.FormatStyle().month(.abbreviated).day()
        return "\(span.start.formatted(f)) – \(span.end.formatted(f))"
    }
    var isOverdue: Bool { !task.isCompleted && (task.due.map { $0 < DateUtil.cal.startOfDay(for: Date()) } ?? false) }
    var priorityColor: Color {
        switch task.priority { case .high: return Color(hex: "#E57373"); case .medium: return Color(hex: "#FFB74D"); case .low: return Color(hex: "#64B5F6"); case .none: return md.outline }
    }
}

/// The step-by-step list under an item; each box ticks off one step.
struct SubtaskChecklist: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.md) var md
    let task: StudyTask
    var tint: Color? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(task.subtasks) { st in
                Button { model.toggleSubtask(task, st.id) } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Image(systemName: st.done ? "checkmark.square.fill" : "square")
                            .font(.system(size: 14)).foregroundStyle(st.done ? (tint ?? md.primary) : md.onSurfaceVariant)
                        Text(st.title).font(.system(size: 12.5)).strikethrough(st.done)
                            .foregroundStyle(st.done ? md.onSurfaceVariant : md.onSurface)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        if let d = st.due.flatMap({ DateUtil.parseDay(String($0.prefix(10))) }) {
                            Text(d.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                                .font(.system(size: 11)).foregroundStyle(md.onSurfaceVariant)
                        }
                    }
                    .padding(.vertical, 5).padding(.horizontal, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(st.done ? "Done" : "Not done"): \(st.title)")
            }
        }
    }
}

struct TaskEditor: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.md) var md
    @Environment(\.dismiss) var dismiss
    @State var task: StudyTask
    @State private var hasDue = false
    @State private var due = Date()
    @State private var hasStart = false
    @State private var start = Date()
    @State private var newStep = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Edit study item").font(.title3.weight(.semibold))
                Spacer()
                IconButton(icon: "xmark", label: "Close") { dismiss() }
            }
            TextField("Title", text: $task.title).textFieldStyle(.roundedBorder).font(.system(size: 15))
            Segmented(options: StudyType.allCases.map { ($0, $0.label) }, selection: $task.type)
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 12) {
                GridRow {
                    Text("Course").foregroundStyle(md.onSurfaceVariant)
                    Picker("", selection: $task.courseId) {
                        Text("No course").tag(String?.none)
                        ForEach(model.lib.semesters) { s in
                            Section(s.name) { ForEach(model.lib.courses.filter { $0.semesterId == s.id }) { c in Text(c.name).tag(Optional(c.id)) } }
                        }
                    }.labelsHidden()
                }
                GridRow {
                    Text("Priority").foregroundStyle(md.onSurfaceVariant)
                    Picker("", selection: $task.priority) { ForEach(Priority.allCases, id: \.self) { Text($0.rawValue.capitalized).tag($0) } }.labelsHidden()
                }
                GridRow {
                    Text("Pomodoros").foregroundStyle(md.onSurfaceVariant)
                    HStack {
                        Stepper("\(task.completedPomodoros) done of \(task.estimatedPomodoros) estimated", value: $task.estimatedPomodoros, in: 1...40)
                    }
                }
                GridRow {
                    Text("Due date").foregroundStyle(md.onSurfaceVariant)
                    HStack {
                        Toggle("", isOn: $hasDue).labelsHidden()
                        if hasDue { DatePicker("", selection: $due, displayedComponents: .date).labelsHidden() }
                        Toggle("Someday", isOn: $task.isSomeday)
                    }
                }
                if hasDue {
                    GridRow {
                        Text("Starts").foregroundStyle(md.onSurfaceVariant)
                        HStack {
                            Toggle("", isOn: $hasStart).labelsHidden()
                            if hasStart { DatePicker("", selection: $start, in: ...due, displayedComponents: .date).labelsHidden() }
                            Text(hasStart ? "Shown as a bar to the due date" : (task.type == .weekStudy ? "Week Study: shown for the 7 days from the due date" : "One day"))
                                .font(.caption).foregroundStyle(md.onSurfaceVariant)
                        }
                    }
                }
            }
            Text("Subtasks").foregroundStyle(md.onSurfaceVariant)
            ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                ForEach($task.subtasks) { $st in
                    HStack(spacing: 8) {
                        Toggle("", isOn: $st.done).labelsHidden().toggleStyle(.checkbox)
                        TextField("Step", text: $st.title).textFieldStyle(.plain)
                        IconButton(icon: "minus.circle", label: "Remove step", size: 22) { task.subtasks.removeAll { $0.id == st.id } }
                    }
                }
                HStack(spacing: 8) {
                    Image(systemName: "plus").foregroundStyle(md.primary).frame(width: 18)
                    TextField("Add a step, press Enter", text: $newStep).textFieldStyle(.plain)
                        .onSubmit {
                            let t = newStep.trimmingCharacters(in: .whitespaces)
                            if !t.isEmpty { task.subtasks.append(Subtask(title: t)); newStep = "" }
                        }
                }
            }
            .padding(8)
            }
            .frame(height: min(220, CGFloat(task.subtasks.count + 1) * 30 + 16))
            .background(md.surfaceHighest, in: RoundedRectangle(cornerRadius: 8))
            Text("Notes").foregroundStyle(md.onSurfaceVariant)
            TextEditor(text: $task.notes).font(.system(size: 13)).frame(height: 90).scrollContentBackground(.hidden)
                .padding(6).background(md.surfaceHighest, in: RoundedRectangle(cornerRadius: 8))
            HStack {
                PillButton(title: "Delete", icon: "trash", kind: .text) { model.delete(task); dismiss() }
                Spacer()
                PillButton(title: "Start Focus", icon: "play.fill", kind: .tonal) { save(); model.focus(on: task); model.selection = "focus"; dismiss() }
                PillButton(title: "Save") { save(); dismiss() }
            }
        }
        .padding(24).frame(width: 520)
        .background(md.surfaceHigh)
        .foregroundStyle(md.onSurface)
        .onAppear {
            if let d = task.due { hasDue = true; due = d }
            if let s = task.startDate.flatMap({ DateUtil.parseDay(String($0.prefix(10))) }) { hasStart = true; start = s }
        }
    }

    func save() {
        task.dueDate = hasDue ? DateUtil.dayString(due) : nil
        task.startDate = hasDue && hasStart && start < due ? DateUtil.dayString(start) : nil
        task.subtasks.removeAll { $0.title.trimmingCharacters(in: .whitespaces).isEmpty }
        model.save(task)
    }
}
