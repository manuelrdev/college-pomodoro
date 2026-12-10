import PomodoroCore
import SwiftUI

let educationOptions: [(String, String)] = [("high_school", "High school student"), ("college", "College student")]

func pickAvatarJPEG() -> String? {
    let p = NSOpenPanel()
    p.allowedContentTypes = [.jpeg, .png, .webP, .heic]
    guard p.runModal() == .OK, let url = p.url, let img = NSImage(contentsOf: url),
          let jpeg = resizedJPEG(img, maxSide: 256, quality: 0.85) else { return nil }
    return jpeg.base64EncodedString()
}

/// Shared form: photo, name, what you are, degree name.
struct ProfileFields: View {
    @Environment(\.md) var md
    @Binding var name: String
    @Binding var education: String
    @Binding var degree: String
    @Binding var avatar: String
    var onSubmit: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 16) {
                Avatar(profile: Profile(username: name, avatarJpegB64: avatar), size: 72)
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        PillButton(title: avatar.isEmpty ? "Add photo" : "Change photo", icon: "photo", kind: .tonal) {
                            if let a = pickAvatarJPEG() { avatar = a }
                        }
                        if !avatar.isEmpty { PillButton(title: "Remove", kind: .text) { avatar = "" } }
                    }
                    Text("Optional · JPEG, PNG, HEIC or WebP").font(.caption).foregroundStyle(md.onSurfaceVariant)
                }
            }
            field("Your name") {
                TextField("First name or nickname", text: $name).textFieldStyle(.roundedBorder).onSubmit(onSubmit)
            }
            field("What are you?") {
                Segmented(options: educationOptions, selection: $education)
            }
            if education == "college" {
                field("Degree name") {
                    TextField("For example Electrical Engineering (optional)", text: $degree).textFieldStyle(.roundedBorder).onSubmit(onSubmit)
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: education)
    }

    func field<C: View>(_ label: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.system(size: 12, weight: .semibold)).foregroundStyle(md.onSurfaceVariant)
            c()
        }
    }
}

/// First-run start screen: introduction → about you → add your courses, or sync
/// everything from your other computer. Shown until a name exists (it can arrive by sync).
struct OnboardingView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.md) var md
    @State private var step = 0 // 0 intro, 1 about you, 2 courses, 3 sync from another computer
    @State private var name = ""
    @State private var education = "college"
    @State private var degree = ""
    @State private var avatar = ""
    @State private var imported: SyllabusImport.Summary?

    var canContinue: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        ZStack {
            SceneBackdrop()
            LinearGradient(colors: [.black.opacity(0.15), .black.opacity(0.55)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            Group {
                switch step {
                case 1: card(width: 540) { aboutYou }
                case 2: card(width: 600) { courses }
                case 3: card(width: 640) { syncStep }
                default: intro
                }
            }
            .id(step)
            .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 16)), removal: .opacity))
        }
        .animation(.smooth(duration: 0.45), value: step)
        .foregroundStyle(md.onSurface)
    }

    func card<C: View>(width: CGFloat, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 22) { c() }
            .padding(34).frame(width: width)
            .background(md.surfaceLow.opacity(0.88), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .shadow(color: .black.opacity(0.35), radius: 30, y: 12)
    }

    func header(_ title: String, _ sub: String, back: Int? = nil) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let back {
                Button { step = back } label: { Label("Back", systemImage: "chevron.left").font(.callout) }
                    .buttonStyle(.plain).foregroundStyle(md.primary).padding(.bottom, 4)
            }
            Text(title).font(.system(size: 28, weight: .semibold))
            Text(sub).foregroundStyle(md.onSurfaceVariant).fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: steps

    var intro: some View {
        VStack(spacing: 28) {
            VStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 96, height: 96)
                    .shadow(color: .black.opacity(0.4), radius: 16, y: 8)
                Text("College Pomodoro").font(.system(size: 40, weight: .bold)).foregroundStyle(.white)
                Text("Plan your semester. Focus in short sessions. Never miss a deadline.")
                    .font(.title3).foregroundStyle(.white.opacity(0.85))
            }
            HStack(spacing: 14) {
                feature("calendar", "Your semester at a glance", "Courses, assignments, quizzes and exams on one calendar.")
                feature("doc.text.magnifyingglass", "Syllabus to calendar", "Let any AI read your syllabus PDF, then import every due date at once.")
                feature("timer", "Focus timer", "Pomodoro sessions with calming scenes and soundscapes.")
                feature("arrow.triangle.2.circlepath", "Mac and Windows", "Pair your computers with a code and they stay in sync.")
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: 900)
            VStack(spacing: 12) {
                PillButton(title: "Get started", icon: "arrow.right", large: true) { step = 1 }
                Button { step = 3 } label: {
                    Label("I already use College Pomodoro on another computer", systemImage: "arrow.triangle.2.circlepath")
                        .font(.callout.weight(.medium))
                }
                .buttonStyle(.plain).foregroundStyle(.white.opacity(0.9))
            }
        }
        .padding(40)
    }

    func feature(_ icon: String, _ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: icon).font(.system(size: 22, weight: .medium)).foregroundStyle(md.primary)
                .frame(width: 44, height: 44).background(md.primaryContainer.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
            Text(title).font(.system(size: 14, weight: .semibold))
            Text(text).font(.callout).foregroundStyle(md.onSurfaceVariant).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(18).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(md.surfaceLow.opacity(0.82), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    var aboutYou: some View {
        Group {
            header("About you", "This appears at the top of the sidebar. Change it any time by clicking your name.", back: 0)
            ProfileFields(name: $name, education: $education, degree: $degree, avatar: $avatar, onSubmit: saveProfile)
            HStack {
                Text("Step 1 of 2").font(.caption).foregroundStyle(md.onSurfaceVariant)
                Spacer()
                PillButton(title: "Continue", icon: "arrow.right", large: true) { saveProfile() }
                    .disabled(!canContinue).opacity(canContinue ? 1 : 0.45)
            }
        }
    }

    var courses: some View {
        Group {
            header("Add your courses", "The fastest way: import your syllabus. You can also do this later with Import at the bottom of the sidebar.")
            SyllabusImportPanel { imported = $0 }
            HStack {
                Text("Step 2 of 2").font(.caption).foregroundStyle(md.onSurfaceVariant)
                Spacer()
                PillButton(title: imported == nil ? "Skip for now" : "Open my calendar", icon: imported == nil ? nil : "calendar",
                           kind: imported == nil ? .text : .filled, large: imported != nil) { finish() }
            }
        }
    }

    var syncStep: some View {
        Group {
            header("Sync from your other computer",
                   "On the computer you already use, click your name in the sidebar and press Pair a device. Then choose it below and type the code it shows. Everything — courses, tasks, focus history, settings and your profile — copies over, and this screen closes by itself.",
                   back: 0)
            ScrollView { SyncSection(initialMode: "join").padding(.trailing, 4) }.frame(maxHeight: 420)
            HStack {
                Spacer()
                PillButton(title: "Set up as new instead", kind: .text) { step = 1 }
            }
        }
    }

    // MARK: actions

    func saveProfile() {
        guard canContinue else { return }
        model.onboardingActive = true // keep this screen for step 2
        model.updateProfile {
            $0.username = name.trimmingCharacters(in: .whitespaces)
            $0.education = education
            $0.degreeName = education == "college" ? degree.trimmingCharacters(in: .whitespaces) : ""
            $0.avatarJpegB64 = avatar
        }
        step = 2
    }

    func finish() {
        model.selection = "calendar"
        model.onboardingActive = false
    }
}

/// Top of the sidebar: photo, name and what you study. Opens the profile.
struct SidebarProfileButton: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.md) var md
    @State private var hover = false
    var body: some View {
        let p = model.lib.profile
        Button { model.showProfile = true } label: {
            HStack(spacing: 10) {
                Avatar(profile: p, size: 36)
                VStack(alignment: .leading, spacing: 1) {
                    Text(p.username).font(.system(size: 14, weight: .semibold)).foregroundStyle(md.onSurface).lineLimit(1)
                    if !p.subtitle.isEmpty {
                        Text(p.subtitle).font(.system(size: 11)).foregroundStyle(md.onSurfaceVariant).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(md.onSurfaceVariant)
                    .opacity(hover ? 1 : 0)
            }
            .padding(.horizontal, 8).padding(.vertical, 6)
            .background(hover ? md.onSurface.opacity(0.06) : .clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help("Profile, account and device sync")
        .accessibilityLabel("Profile: \(p.username)")
    }
}

/// Profile sheet: who you are, account and syncing between computers.
struct ProfileView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.md) var md
    @Environment(\.dismiss) var dismiss
    @State private var name = ""
    @State private var education = "college"
    @State private var degree = ""
    @State private var avatar = ""
    @State private var confirmDelete = false
    @State private var typed = ""

    var dirty: Bool {
        let p = model.lib.profile
        return name != p.username || education != p.education || degree != p.degreeName || avatar != p.avatarJpegB64
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Profile & Sync").font(.system(size: 20, weight: .semibold))
                Spacer()
                IconButton(icon: "xmark", label: "Close profile") { dismiss() }
            }.padding(.horizontal, 28).padding(.top, 18).padding(.bottom, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Section2(title: "Profile") {
                        VStack(alignment: .leading, spacing: 14) {
                            ProfileFields(name: $name, education: $education, degree: $degree, avatar: $avatar, onSubmit: save)
                            HStack {
                                Text("Synced to your paired computers.").font(.caption).foregroundStyle(md.onSurfaceVariant)
                                Spacer()
                                PillButton(title: "Save", kind: .tonal) { save() }
                                    .disabled(!dirty || name.trimmingCharacters(in: .whitespaces).isEmpty)
                                    .opacity(dirty ? 1 : 0.45)
                            }
                        }.padding(.vertical, 10)
                    }
                    Section2(title: "Account") {
                        VStack(alignment: .leading, spacing: 6) {
                            Label("Local account — no email or password", systemImage: "lock.shield")
                            Text("Your study data stays on your computers and syncs directly between your Mac and Windows PC over Wi‑Fi once you pair them below. Nothing is uploaded to a cloud service.")
                                .font(.caption).foregroundStyle(md.onSurfaceVariant).fixedSize(horizontal: false, vertical: true)
                        }.padding(.vertical, 8)
                    }
                    SyncSection()
                    Section2(title: "Account Management") {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Delete Data")
                                Text("Removes all semesters, courses, tasks, calendar items and focus records — also on paired devices. Settings and profile are kept.")
                                    .font(.caption).foregroundStyle(md.onSurfaceVariant).fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer()
                            PillButton(title: "Delete Data…", kind: .outlined) { typed = ""; confirmDelete = true }
                        }.padding(.vertical, 8)
                    }
                }
                .padding(.horizontal, 28).padding(.bottom, 28)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .foregroundStyle(md.onSurface)
        .frame(width: 720, height: 680)
        .background(md.surfaceHigh)
        .onAppear(perform: load)
        .onChange(of: model.lib.profile) { _, _ in if !dirty { load() } }
        .sheet(isPresented: $confirmDelete) {
            VStack(alignment: .leading, spacing: 14) {
                Text("Delete all study data?").font(.title3.weight(.semibold))
                Text("This cannot be undone. Paired devices will also remove this data at their next sync. Type DELETE to confirm.")
                    .fixedSize(horizontal: false, vertical: true)
                TextField("DELETE", text: $typed).textFieldStyle(.roundedBorder)
                HStack {
                    Spacer()
                    PillButton(title: "Cancel", kind: .text) { confirmDelete = false }
                    PillButton(title: "Delete Data") {
                        model.store.deleteStudyData(); model.afterWrite(); model.activeTaskId = nil; confirmDelete = false
                        model.banner = "All study data deleted."
                    }.disabled(typed != "DELETE").opacity(typed == "DELETE" ? 1 : 0.4)
                }
            }.padding(24).frame(width: 420).background(md.surfaceHigh).environment(\.md, md)
        }
    }

    func load() {
        let p = model.lib.profile
        name = p.username; education = p.education.isEmpty ? "college" : p.education; degree = p.degreeName; avatar = p.avatarJpegB64
    }

    func save() {
        let n = name.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { return }
        model.updateProfile {
            $0.username = n
            $0.education = education
            $0.degreeName = education == "college" ? degree.trimmingCharacters(in: .whitespaces) : ""
            $0.avatarJpegB64 = avatar
        }
        model.banner = "Profile saved."
    }
}
