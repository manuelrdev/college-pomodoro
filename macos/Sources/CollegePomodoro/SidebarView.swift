import PomodoroCore
import SwiftUI

struct SidebarView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.md) var md
    @State private var newFolder = false
    @State private var newCourse = false

    var body: some View {
        VStack(spacing: 0) {
            TextFieldPill(placeholder: "Search tasks, courses...", text: $model.search, icon: "magnifyingglass")
                .padding(.horizontal, 12).padding(.top, 12).padding(.bottom, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    Ticking { NavRow(key: "focus", title: "Focus Timer", icon: "timer", trailing: model.status == .idle ? nil : Fmt.clock(model.displaySeconds), count: nil) }
                    ForEach(smartLists.filter { $0.key == "today" || model.settings.listVisible($0.key) }, id: \.key) { l in
                        let tasks = model.lib.list(l.key)
                        NavRow(key: l.key, title: l.title, icon: l.icon, trailing: Fmt.minutes(model.lib.remainingMinutes(tasks)), count: tasks.count)
                    }
                    NavRow(key: "calendar", title: "Calendar", icon: "calendar", trailing: nil, count: nil)

                    Divider().overlay(md.outlineVariant).padding(.vertical, 8).padding(.horizontal, 8)

                    ForEach(model.lib.semesters) { s in SemesterSection(semester: s) }
                    if model.lib.semesters.isEmpty {
                        Text("Create a semester folder, then add your courses.")
                            .font(.caption).foregroundStyle(md.onSurfaceVariant).padding(12)
                    }
                }
                .padding(.horizontal, 8).padding(.bottom, 12)
            }
            Divider().overlay(md.outlineVariant)
            HStack(spacing: 4) {
                Button { newCourse = true } label: { Label("Course", systemImage: "plus").lineLimit(1) }
                    .help("Add a course")
                    .disabled(model.lib.semesters.isEmpty)
                    .popover(isPresented: $newCourse) { NewCourseForm(done: { newCourse = false }).environment(\.md, md) }
                Spacer()
                Button { model.showImport = true } label: { Label("Import", systemImage: "square.and.arrow.down").lineLimit(1) }
                    .help("Import a syllabus (assignments, exams, quizzes) from a JSON file")
                Spacer()
                Button { newFolder = true } label: { Label("Folder", systemImage: "folder.badge.plus").lineLimit(1) }
                    .help("New semester folder")
                    .popover(isPresented: $newFolder) { NewSemesterForm(done: { newFolder = false }).environment(\.md, md) }
            }
            .buttonStyle(.plain).font(.system(size: 12, weight: .medium)).foregroundStyle(md.primary)
            .padding(.horizontal, 16).frame(height: 44)
        }
    }
}

struct NavRow: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.md) var md
    let key: String
    let title: String
    let icon: String
    var dot: Color? = nil
    let trailing: String?
    let count: Int?
    var indent: CGFloat = 0
    @State private var hover = false
    var body: some View {
        let on = model.selection == key
        Button { model.selection = key } label: {
            HStack(spacing: 10) {
                if let dot { Circle().fill(dot).frame(width: 10, height: 10).frame(width: 18) }
                else { Image(systemName: icon).frame(width: 18) }
                Text(title).lineLimit(1)
                Spacer(minLength: 4)
                if let trailing { Text(trailing).font(.system(size: 11)).monospacedDigit().foregroundStyle(on ? md.onSecondaryContainer.opacity(0.8) : md.onSurfaceVariant) }
                if let count { Text("\(count)").font(.system(size: 11, weight: .semibold)).monospacedDigit().frame(minWidth: 16, alignment: .trailing) }
            }
            .font(.system(size: 13, weight: on ? .semibold : .regular))
            .foregroundStyle(on ? md.onSecondaryContainer : md.onSurface)
            .padding(.leading, 12 + indent).padding(.trailing, 12).frame(height: 36)
            .background(on ? md.secondaryContainer : (hover ? md.onSurface.opacity(0.06) : .clear), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain).onHover { hover = $0 }
    }
}

struct SemesterSection: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.md) var md
    let semester: Semester
    @State private var renaming = false
    @State private var name = ""
    @State private var dropTarget = false

    var body: some View {
        let courses = model.lib.courses.filter { $0.semesterId == semester.id && $0.isVisible }
        let tasks = model.lib.tasks.filter { t in !t.isCompleted && courses.contains { $0.id == t.courseId } }
        VStack(alignment: .leading, spacing: 2) {
            Button {
                var s = semester; s.isExpanded.toggle(); model.save(s)
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: semester.isExpanded ? "chevron.down" : "chevron.right").font(.system(size: 10, weight: .bold)).frame(width: 10)
                    Image(systemName: "folder").frame(width: 18)
                    Text(semester.name).fontWeight(.semibold).lineLimit(1)
                    Spacer()
                    Text(Fmt.minutes(model.lib.remainingMinutes(tasks))).font(.system(size: 11)).foregroundStyle(md.onSurfaceVariant)
                    Text("\(tasks.count)").font(.system(size: 11, weight: .semibold)).frame(minWidth: 16, alignment: .trailing)
                }
                .font(.system(size: 13)).foregroundStyle(md.onSurface)
                .padding(.horizontal, 12).frame(height: 34).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .contextMenu {
                Button("Rename…") { name = semester.name; renaming = true }
                Button("Delete Folder, Its Courses and Items", role: .destructive) { model.deleteSemester(semester) }
            }
            .popover(isPresented: $renaming) {
                RenameForm(title: "Rename folder", name: $name) { var s = semester; s.name = name; model.save(s); renaming = false }.environment(\.md, md)
            }
            if semester.isExpanded {
                ForEach(courses) { c in CourseRow(course: c) }
            }
        }
        // Drop a course anywhere on a folder (header or its courses) to move it there.
        .background(dropTarget ? md.primary.opacity(0.14) : .clear, in: RoundedRectangle(cornerRadius: 14))
        .overlay { if dropTarget { RoundedRectangle(cornerRadius: 14).strokeBorder(md.primary.opacity(0.6), lineWidth: 1.5) } }
        .dropDestination(for: String.self) { items, _ in
            guard let id = items.first(where: { $0.hasPrefix("cpomo-course:") })?.dropFirst("cpomo-course:".count) else { return false }
            withAnimation(.smooth) { model.moveCourse(String(id), to: semester.id) }
            return true
        } isTargeted: { dropTarget = $0 }
        .animation(.smooth(duration: 0.2), value: dropTarget)
    }
}

struct CourseRow: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.md) var md
    let course: Course
    @State private var renaming = false
    @State private var name = ""
    @State private var coloring = false
    var body: some View {
        let tasks = model.lib.list("course:\(course.id)")
        NavRow(key: "course:\(course.id)", title: course.name, icon: "", dot: Color(hex: course.colorHex),
               trailing: Fmt.minutes(model.lib.remainingMinutes(tasks)), count: tasks.count, indent: 18)
            .draggable("cpomo-course:\(course.id)") {
                HStack(spacing: 8) {
                    Circle().fill(Color(hex: course.colorHex)).frame(width: 10, height: 10)
                    Text(course.name).font(.system(size: 13, weight: .medium))
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(md.secondaryContainer, in: Capsule())
                .foregroundStyle(md.onSecondaryContainer)
            }
            .contextMenu {
                Menu("Move to Folder") {
                    ForEach(model.lib.semesters.filter { $0.id != course.semesterId }) { s in
                        Button(s.name) { model.moveCourse(course.id, to: s.id) }
                    }
                }
                Button("Rename…") { name = course.name; renaming = true }
                Button("Color…") { coloring = true }
                Button("Hide Course") { var c = course; c.isVisible = false; model.save(c) }
                Button("Delete Course and Its Items", role: .destructive) { model.deleteCourse(course) }
            }
            .popover(isPresented: $renaming) {
                RenameForm(title: "Rename course", name: $name) { var c = course; c.name = name; model.save(c); renaming = false }.environment(\.md, md)
            }
            .popover(isPresented: $coloring) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Course color").font(.headline)
                    ColorSwatches(selection: model.lib.courses.first { $0.id == course.id }?.colorHex ?? course.colorHex) { hex in
                        if var c = model.lib.courses.first(where: { $0.id == course.id }) { c.colorHex = hex; model.save(c) }
                    }
                }
                .padding(16).environment(\.md, md)
            }
    }
}

struct RenameForm: View {
    @Environment(\.md) var md
    let title: String
    @Binding var name: String
    let save: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            TextField("Name", text: $name).textFieldStyle(.roundedBorder).frame(width: 240).onSubmit(save)
            HStack { Spacer(); PillButton(title: "Save", action: save) }
        }.padding(16).background(md.surfaceHigh)
    }
}

struct NewSemesterForm: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.md) var md
    let done: () -> Void
    @State private var name = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("New semester folder").font(.headline)
            TextField("e.g. Spring 2027", text: $name).textFieldStyle(.roundedBorder).frame(width: 240)
                .onSubmit { model.addSemester(name); done() }
            HStack {
                Spacer()
                PillButton(title: "Cancel", kind: .text, action: done)
                PillButton(title: "Create") { model.addSemester(name); done() }
            }
        }.padding(16).background(md.surfaceHigh)
    }
}

struct NewCourseForm: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.md) var md
    let done: () -> Void
    @State private var name = ""
    @State private var semesterId = ""
    @State private var color = courseColors[0]
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("New course").font(.headline)
            TextField("e.g. Calculus 1", text: $name).textFieldStyle(.roundedBorder).frame(width: 260)
            Picker("Semester", selection: $semesterId) {
                ForEach(model.lib.semesters) { Text($0.name).tag($0.id) }
            }
            ColorSwatches(selection: color) { color = $0 }
            HStack {
                Spacer()
                PillButton(title: "Cancel", kind: .text, action: done)
                PillButton(title: "Add Course") { model.addCourse(name, semesterId: semesterId, color: color); done() }
            }
        }
        .padding(16).background(md.surfaceHigh)
        .onAppear { semesterId = model.lib.semesters.last?.id ?? "" }
    }
}
