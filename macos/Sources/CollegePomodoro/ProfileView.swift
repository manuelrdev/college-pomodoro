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

/// First-run screen: shown until the profile has a name.
struct OnboardingView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.md) var md
    @State private var name = ""
    @State private var education = "college"
    @State private var degree = ""
    @State private var avatar = ""

    var canContinue: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        ZStack {
            md.background.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Welcome").font(.system(size: 30, weight: .semibold))
                    Text("Tell us a little about you. You can change this any time by clicking your name.")
                        .foregroundStyle(md.onSurfaceVariant)
                }
                ProfileFields(name: $name, education: $education, degree: $degree, avatar: $avatar, onSubmit: finish)
                HStack {
                    Spacer()
                    PillButton(title: "Get started", icon: "arrow.right", large: true) { finish() }
                        .disabled(!canContinue).opacity(canContinue ? 1 : 0.45)
                }
            }
            .padding(36).frame(width: 520)
            .background(md.surfaceLow, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        }
        .foregroundStyle(md.onSurface)
    }

    func finish() {
        guard canContinue else { return }
        model.updateProfile {
            $0.username = name.trimmingCharacters(in: .whitespaces)
            $0.education = education
            $0.degreeName = education == "college" ? degree.trimmingCharacters(in: .whitespaces) : ""
            $0.avatarJpegB64 = avatar
        }
        model.selection = "calendar"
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
