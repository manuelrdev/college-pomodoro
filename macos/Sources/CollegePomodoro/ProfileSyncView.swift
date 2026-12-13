import AppKit
import PomodoroCore
import SwiftUI

/// Profile & Sync: a compact frosted-glass sheet (dark glass tinted by the current background).
/// Profile card → Cloud Sync card (iCloud Drive / Google Drive, synced devices, optional Wi‑Fi) → footer.
struct ProfileView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var syncTicker: SyncTicker
    @Environment(\.md) var md
    @Environment(\.dismiss) var dismiss
    @State private var name = ""
    @State private var education = "college"
    @State private var degree = ""
    @State private var avatar = ""
    @State private var confirmDelete = false
    @State private var typed = ""
    @State private var wifiOpen = false
    @State private var cloudError: String?


    var dirty: Bool {
        let p = model.lib.profile
        return name != p.username || education != (p.education.isEmpty ? "college" : p.education) || degree != p.degreeName || avatar != p.avatarJpegB64
    }

    /// Follows the current background (accent and tint).
    var pal: Palette { model.sheetColors }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text("Profile & Sync").font(.system(size: 17, weight: .semibold))
                HStack {
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).frame(width: 26, height: 26)
                            .background(Color.white.opacity(0.08), in: Circle())
                            .overlay(Circle().strokeBorder(Color.white.opacity(0.12)))
                    }.buttonStyle(.plain).help("Close")
                }
            }.padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 12)
            ScrollView {
                VStack(spacing: 12) {
                    profileCard
                    cloudCard
                }.padding(.horizontal, 20).padding(.bottom, 12)
            }.scrollIndicators(.never)
            footer.padding(.horizontal, 20).padding(.vertical, 12)
                .background(Color.black.opacity(0.18))
                .overlay(alignment: .top) { Rectangle().fill(Color.white.opacity(0.07)).frame(height: 1) }
        }
        .foregroundStyle(.white)
        .tint(pal.primary)
        .frame(width: 620, height: 690)
        .background(LinearGradient(colors: [pal.surfaceHigh, pal.surfaceLowest], startPoint: .top, endPoint: .bottom))
        .environment(\.colorScheme, .dark)
        .environment(\.sheetPalette, pal)
        .animation(.easeInOut(duration: 0.6), value: model.backgroundId)
        .onAppear(perform: load)
        .onChange(of: model.lib.profile) { _, _ in if !dirty { load() } }
        .sheet(isPresented: $confirmDelete) { deleteSheet }
    }

    // MARK: profile

    var profileCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 16) {
                    ZStack(alignment: .bottomTrailing) {
                        Avatar(profile: Profile(username: name, avatarJpegB64: avatar), size: 68)
                            .overlay(Circle().strokeBorder(pal.primary.opacity(0.7), lineWidth: 2).padding(-3))
                        Menu {
                            Button(avatar.isEmpty ? "Choose photo…" : "Change photo…") { if let a = pickAvatarJPEG() { avatar = a } }
                            if !avatar.isEmpty { Button("Remove photo", role: .destructive) { avatar = "" } }
                        } label: {
                            Image(systemName: "camera.fill").font(.system(size: 10, weight: .semibold)).foregroundStyle(pal.onPrimary)
                                .frame(width: 24, height: 24).background(pal.primary, in: Circle())
                                .overlay(Circle().strokeBorder(pal.surfaceHigh, lineWidth: 2))
                        }
                        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
                        .offset(x: 4, y: 4).help("Profile photo")
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(name.trimmingCharacters(in: .whitespaces).isEmpty ? "Your name" : name)
                            .font(.system(size: 18, weight: .semibold)).lineLimit(1)
                        Text(subtitle).font(.system(size: 13)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                    }
                    Spacer()
                }
                HStack(alignment: .top, spacing: 12) {
                    field("Display Name") { GlassField(placeholder: "First name or nickname", text: $name, onSubmit: save) }
                    field("What are you?") {
                        HStack(spacing: 4) {
                            ForEach([("high_school", "High School"), ("college", "College")], id: \.0) { opt in
                                Button { education = opt.0 } label: {
                                    HStack(spacing: 4) {
                                        if education == opt.0 { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)) }
                                        Text(opt.1).font(.system(size: 12, weight: .medium))
                                    }
                                    .foregroundStyle(education == opt.0 ? pal.onPrimary : .white.opacity(0.75))
                                    .frame(maxWidth: .infinity).frame(height: 28)
                                    .background(education == opt.0 ? pal.primary : .clear, in: Capsule())
                                    .contentShape(Capsule())
                                }.buttonStyle(.plain)
                            }
                        }
                        .padding(3).background(Color.white.opacity(0.06), in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.12)))
                    }.frame(width: 230)
                }
                field(education == "college" ? "Degree / Major" : "School or grade (optional)") {
                    GlassField(placeholder: education == "college" ? "For example Electrical Engineering" : "For example Grade 11", text: $degree, onSubmit: save)
                }
                HStack {
                    Spacer()
                    Button(action: save) {
                        Text("Save Changes").font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(pal.onPrimary)
                            .padding(.horizontal, 16).frame(height: 32)
                            .background(pal.primary, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(!dirty || name.trimmingCharacters(in: .whitespaces).isEmpty)
                    .opacity(dirty && !name.trimmingCharacters(in: .whitespaces).isEmpty ? 1 : 0.4)
                }
            }
            .animation(.easeInOut(duration: 0.18), value: education)
        }
    }

    var subtitle: String {
        let d = degree.trimmingCharacters(in: .whitespaces)
        if !d.isEmpty { return d }
        return education == "college" ? "College student" : "High school student"
    }

    func field<C: View>(_ label: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.55))
            c()
        }
    }

    // MARK: cloud sync

    var cloudCard: some View {
        let _ = syncTicker.tick
        let cloud = model.cloud
        let provider = cloud.provider
        return GlassCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Cloud Sync · Works Anywhere").font(.system(size: 14, weight: .semibold))
                        TimelineView(.periodic(from: .now, by: 20)) { _ in StatusLine(status: cloud.status) }
                    }
                    Spacer()
                    Button { cloud.syncNow(); Task { await model.sync.syncAll() } } label: {
                        Label("Sync Now", systemImage: "arrow.triangle.2.circlepath").font(.system(size: 12, weight: .medium))
                            .padding(.horizontal, 12).frame(height: 28)
                            .background(Color.white.opacity(0.08), in: Capsule())
                            .overlay(Capsule().strokeBorder(Color.white.opacity(0.14)))
                    }.buttonStyle(.plain).disabled(provider == .none && model.sync.peers.isEmpty)
                }
                HStack(spacing: 12) {
                    ProviderCard(icon: AnyView(Image(systemName: "icloud.fill").font(.system(size: 20)).foregroundStyle(Color(red: 0.55, green: 0.75, blue: 1))),
                                 title: "iCloud Drive", subtitle: "Mac & Windows via iCloud folder",
                                 active: provider == .icloud, detail: nil,
                                 connect: connectICloud, disconnect: { cloud.disconnect() })
                    ProviderCard(icon: AnyView(DriveGlyph().frame(width: 22, height: 20)),
                                 title: "Google Drive", subtitle: "Drive folder on each computer",
                                 active: provider == .gdrive, detail: provider == .gdrive ? googleAccount(cloud.root) : nil,
                                 connect: connectGoogle, disconnect: { cloud.disconnect() })
                }
                if let cloudError {
                    Text(cloudError).font(.system(size: 12)).foregroundStyle(Color(red: 1, green: 0.6, blue: 0.6)).fixedSize(horizontal: false, vertical: true)
                }
                if provider != .none, let root = cloud.root {
                    HStack(spacing: 10) {
                        Image(systemName: "folder.fill").foregroundStyle(pal.primary)
                        Text("Sync Folder: ").foregroundStyle(.white.opacity(0.6)) + Text("\(friendlyRoot(root, provider)) / \(CloudSync.folderName)")
                        Spacer()
                        Button("Change") { changeFolder(provider) }.buttonStyle(GhostButton())
                    }.font(.system(size: 12)).lineLimit(1)
                    devicesStrip(cloud.devices)
                } else {
                    Text("Choose the same service on your Mac and your Windows PC (install iCloud for Windows or Google Drive for desktop there). They then stay in sync on any Wi‑Fi or network.")
                        .font(.system(size: 12)).foregroundStyle(.white.opacity(0.55)).fixedSize(horizontal: false, vertical: true)
                }
                Divider().overlay(Color.white.opacity(0.08))
                DisclosureGroup(isExpanded: $wifiOpen) {
                    SyncSection(compact: true).padding(.top, 6)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "wifi").foregroundStyle(pal.primary)
                        Text("Local Wi‑Fi Sync").font(.system(size: 13, weight: .medium))
                        Text(model.sync.peers.isEmpty ? "Pair a device on the same network" : "\(model.sync.peers.count) paired")
                            .font(.system(size: 12)).foregroundStyle(.white.opacity(0.5))
                    }
                    .contentShape(Rectangle()).onTapGesture { withAnimation { wifiOpen.toggle() } }
                }
            }
        }
    }

    func devicesStrip(_ devices: [CloudDevice]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Synced devices").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.55))
            TimelineView(.periodic(from: .now, by: 30)) { _ in
                VStack(spacing: 6) {
                    ForEach(devices) { d in
                        HStack(spacing: 10) {
                            Image(systemName: d.platform == "windows" ? "pc" : "laptopcomputer").frame(width: 20).foregroundStyle(.white.opacity(0.75))
                            Text(d.name).font(.system(size: 13)).lineLimit(1)
                            Spacer()
                            Text(d.isThis ? "This Mac" : "\(d.platform == "windows" ? "Windows" : "Mac") · \(Fmt.relative(d.updatedAt))")
                                .font(.system(size: 12)).foregroundStyle(.white.opacity(0.55))
                        }
                    }
                    if devices.count < 2 {
                        Text("Waiting for your other computer to join this folder…").font(.system(size: 12)).foregroundStyle(.white.opacity(0.45))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
        .padding(12)
        .background(Color.black.opacity(0.18), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.white.opacity(0.08)))
    }

    func connectICloud() {
        cloudError = nil
        guard let root = CloudSync.iCloudDriveRoot else {
            cloudError = "iCloud Drive isn't turned on for this Mac. Turn it on in System Settings → your name → iCloud → iCloud Drive, then try again."
            return
        }
        connect(.icloud, root)
    }

    func connectGoogle() {
        cloudError = nil
        if let root = CloudSync.googleDriveRoots.first { connect(.gdrive, root); return }
        // Not found where Google Drive for desktop normally lives: let the user point at their Drive folder.
        if let root = chooseFolder(message: "Choose your Google Drive folder (install Google Drive for desktop and sign in first).") {
            connect(.gdrive, root)
        } else {
            cloudError = "Google Drive for desktop wasn't found. Install it from google.com/drive/download, sign in, then press Connect again."
        }
    }

    func changeFolder(_ p: CloudProvider) {
        if let root = chooseFolder(message: "Choose the folder to sync through. Pick the same cloud folder on your other computer.") {
            connect(p == .none ? .folder : p, root)
        }
    }

    func connect(_ p: CloudProvider, _ root: URL) {
        do { try model.cloud.connect(p, root: root); model.syncTick += 1 } catch { cloudError = error.localizedDescription }
    }

    func chooseFolder(message: String) -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true; panel.canChooseFiles = false; panel.canCreateDirectories = true
        panel.message = message; panel.prompt = "Use Folder"
        return panel.runModal() == .OK ? panel.url : nil
    }

    func friendlyRoot(_ root: URL, _ p: CloudProvider) -> String {
        if let ic = CloudSync.iCloudDriveRoot, root.standardizedFileURL == ic.standardizedFileURL { return "iCloud Drive" }
        if root.path.contains("/CloudStorage/GoogleDrive-") { return "Google Drive" + (root.lastPathComponent.hasPrefix("GoogleDrive-") ? "" : " / \(root.lastPathComponent)") }
        return root.lastPathComponent
    }

    /// "GoogleDrive-name@gmail.com/My Drive" → the account shown on the card (local display only).
    func googleAccount(_ root: URL?) -> String {
        guard let root else { return "Connected" }
        let parts = root.pathComponents
        if let g = parts.first(where: { $0.hasPrefix("GoogleDrive-") }) { return String(g.dropFirst("GoogleDrive-".count)) }
        return root.lastPathComponent
    }

    // MARK: footer

    var footer: some View {
        HStack {
            Button { model.exportBackup() } label: {
                Label("Export Backup", systemImage: "square.and.arrow.up")
            }.buttonStyle(GhostButton())
            Spacer()
            Button { typed = ""; confirmDelete = true } label: {
                Label("Delete Data…", systemImage: "trash")
            }.buttonStyle(GhostButton(tint: Color(red: 1, green: 0.45, blue: 0.45)))
        }
        .padding(.horizontal, 2)
    }

    var deleteSheet: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Delete all study data?").font(.title3.weight(.semibold))
            Text("Removes all semesters, courses, tasks, calendar items and focus records, also on your synced computers. Your profile and settings are kept. This cannot be undone. Type DELETE to confirm.")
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
            $0.degreeName = degree.trimmingCharacters(in: .whitespaces)
            $0.avatarJpegB64 = avatar
        }
        model.banner = "Profile saved."
    }
}

/// Frosted container used by the Profile & Sync cards.
struct GlassCard<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content.padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.12)))
    }
}

private struct SheetPaletteKey: EnvironmentKey { static let defaultValue = PaletteKey.defaultValue }
extension EnvironmentValues {
    /// Profile & Sync's colours (dark, from the current background).
    var sheetPalette: Palette { get { self[SheetPaletteKey.self] } set { self[SheetPaletteKey.self] = newValue } }
}

struct GlassField: View {
    @Environment(\.sheetPalette) var pal
    let placeholder: String
    @Binding var text: String
    var onSubmit: () -> Void = {}
    @FocusState private var focused: Bool
    var body: some View {
        TextField(placeholder, text: $text).textFieldStyle(.plain).focused($focused).onSubmit(onSubmit)
            .font(.system(size: 13)).padding(.horizontal, 12).frame(height: 34)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(focused ? pal.primary.opacity(0.8) : Color.white.opacity(0.12), lineWidth: focused ? 1.5 : 1))
    }
}

struct GhostButton: ButtonStyle {
    var tint: Color = .white
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 12, weight: .medium)).foregroundStyle(tint)
            .padding(.horizontal, 12).frame(height: 28)
            .background(tint.opacity(configuration.isPressed ? 0.16 : 0.08), in: Capsule())
            .overlay(Capsule().strokeBorder(tint.opacity(0.18)))
    }
}

/// Live status: green synced, amber pulsing syncing, gray not connected, red issue.
struct StatusLine: View {
    let status: CloudStatus
    @State private var pulse = false
    var body: some View {
        let (color, text): (Color, String) = {
            switch status {
            case .notConnected: return (.gray, "Not connected")
            case .syncing: return (.orange, "Syncing…")
            case .synced(let t): return (.green, "Synced · \(Fmt.relative(t))")
            case .issue(let m): return (.red, "Sync issue — \(m)")
            }
        }()
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8)
                .opacity(status == .syncing && pulse ? 0.35 : 1)
                .animation(status == .syncing ? .easeInOut(duration: 0.7).repeatForever() : .default, value: pulse)
            Text(text).font(.system(size: 12)).foregroundStyle(.white.opacity(0.65)).lineLimit(1)
        }
        .onAppear { pulse = true }
    }
}

struct ProviderCard: View {
    @Environment(\.sheetPalette) var pal
    let icon: AnyView
    let title: String
    let subtitle: String
    let active: Bool
    let detail: String?
    let connect: () -> Void
    let disconnect: () -> Void
    @State private var hover = false
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                icon.frame(width: 34, height: 34).background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 14, weight: .semibold))
                    Text(active ? (detail ?? subtitle) : subtitle).font(.system(size: 11)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            HStack {
                if active {
                    Label("Connected", systemImage: "checkmark.circle.fill").font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color(red: 0.45, green: 0.9, blue: 0.55))
                        .padding(.horizontal, 8).frame(height: 22).background(Color.green.opacity(0.16), in: Capsule())
                    Spacer()
                    Button("Disconnect", action: disconnect).buttonStyle(GhostButton(tint: .white.opacity(0.85)))
                } else {
                    Spacer()
                    Button(action: connect) {
                        Text("Connect").font(.system(size: 12, weight: .semibold)).foregroundStyle(pal.onPrimary)
                            .padding(.horizontal, 14).frame(height: 28).background(pal.primary, in: Capsule())
                    }.buttonStyle(.plain)
                }
            }
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(active ? 0.08 : (hover ? 0.06 : 0.04)), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
            .strokeBorder(active ? pal.primary.opacity(0.85) : Color.white.opacity(0.12), lineWidth: active ? 1.5 : 1))
        .shadow(color: active ? pal.primary.opacity(0.35) : .clear, radius: 10)
        .onHover { hover = $0 }
    }
}

/// A simple three-colour Drive triangle.
struct DriveGlyph: View {
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let top = CGPoint(x: w / 2, y: 0), left = CGPoint(x: 0, y: h * 0.86), right = CGPoint(x: w, y: h * 0.86)
            ZStack {
                Path { p in p.move(to: top); p.addLine(to: left) }.stroke(Color(red: 0.13, green: 0.65, blue: 0.33), style: .init(lineWidth: 4, lineCap: .round))
                Path { p in p.move(to: left); p.addLine(to: right) }.stroke(Color(red: 0.26, green: 0.52, blue: 0.96), style: .init(lineWidth: 4, lineCap: .round))
                Path { p in p.move(to: right); p.addLine(to: top) }.stroke(Color(red: 0.98, green: 0.74, blue: 0.02), style: .init(lineWidth: 4, lineCap: .round))
            }
        }
    }
}
