import PomodoroCore
import AppKit
import SwiftUI

extension Color {
    init(_ c: RGB) { self.init(.sRGB, red: Double(c.r) / 255, green: Double(c.g) / 255, blue: Double(c.b) / 255) }
    init(hex: String) { self.init(RGB(hex: hex) ?? RGB(128, 128, 128)) }
}

/// SwiftUI view of an M3 scheme (the `--md-sys-color-*` tokens).
struct Palette {
    let dark: Bool
    let primary, onPrimary, primaryContainer, onPrimaryContainer, secondaryContainer, onSecondaryContainer, tertiary: Color
    let background, onSurface, onSurfaceVariant, outline, outlineVariant: Color
    let surfaceLowest, surfaceLow, surface, surfaceHigh, surfaceHighest, error: Color
    init(_ s: M3.Scheme) {
        dark = s.dark
        primary = Color(s.primary); onPrimary = Color(s.onPrimary); primaryContainer = Color(s.primaryContainer)
        onPrimaryContainer = Color(s.onPrimaryContainer); secondaryContainer = Color(s.secondaryContainer)
        onSecondaryContainer = Color(s.onSecondaryContainer); tertiary = Color(s.tertiary)
        background = Color(s.background); onSurface = Color(s.onSurface); onSurfaceVariant = Color(s.onSurfaceVariant)
        outline = Color(s.outline); outlineVariant = Color(s.outlineVariant)
        surfaceLowest = Color(s.surfaceContainerLowest); surfaceLow = Color(s.surfaceContainerLow); surface = Color(s.surfaceContainer)
        surfaceHigh = Color(s.surfaceContainerHigh); surfaceHighest = Color(s.surfaceContainerHighest); error = Color(s.error)
    }
}

struct PaletteKey: EnvironmentKey {
    static let defaultValue = Palette(M3.scheme(seed: RGB(hex: "#5B9EA0")!, dark: true))
}
extension EnvironmentValues {
    var md: Palette {
        get { self[PaletteKey.self] }
        set { self[PaletteKey.self] = newValue }
    }
}

enum Radius { static let modal: CGFloat = 24, card: CGFloat = 16, row: CGFloat = 12 }

struct Card<Content: View>: View {
    @Environment(\.md) var md
    var radius: CGFloat = Radius.card
    var fill: Color? = nil
    @ViewBuilder var content: Content
    var body: some View {
        content.padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .background((fill ?? md.surface).opacity(0.72), in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

/// M3 filled / tonal / text pill button.
struct PillButton: View {
    enum Kind { case filled, tonal, text, outlined }
    @Environment(\.md) var md
    let title: String
    var icon: String? = nil
    var kind: Kind = .filled
    var large = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon { Image(systemName: icon) }
                Text(title).fontWeight(.medium)
            }
            .font(large ? .system(size: 17, weight: .semibold) : .system(size: 13, weight: .medium))
            .padding(.horizontal, large ? 32 : 16).padding(.vertical, large ? 14 : 8)
            .foregroundStyle(fg)
            .background(bg, in: Capsule())
            .overlay(Capsule().stroke(kind == .outlined ? md.outline : .clear, lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
    var fg: Color { kind == .filled ? md.onPrimary : kind == .tonal ? md.onSecondaryContainer : md.primary }
    var bg: Color { kind == .filled ? md.primary : kind == .tonal ? md.secondaryContainer : .clear }
}

struct IconButton: View {
    @Environment(\.md) var md
    let icon: String
    var label: String
    var size: CGFloat = 32
    var tint: Color? = nil
    var filled = false
    let action: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: size * 0.45, weight: .medium))
                .frame(width: size, height: size)
                .foregroundStyle(filled ? md.onPrimary : (tint ?? md.onSurfaceVariant))
                .background(filled ? md.primary : (hover ? md.onSurface.opacity(0.08) : .clear), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain).help(label).accessibilityLabel(label)
        .onHover { hover = $0 }
    }
}

/// M3 segmented button.
struct Segmented<T: Hashable>: View {
    @Environment(\.md) var md
    let options: [(T, String)]
    @Binding var selection: T
    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(options.enumerated()), id: \.offset) { i, o in
                let on = o.0 == selection
                Button { selection = o.0 } label: {
                    HStack(spacing: 4) {
                        if on { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)) }
                        Text(o.1).font(.system(size: 12, weight: .medium)).lineLimit(1)
                    }
                    .padding(.horizontal, 12).frame(height: 32).frame(maxWidth: .infinity)
                    .foregroundStyle(on ? md.onSecondaryContainer : md.onSurface)
                    .background(on ? md.secondaryContainer : .clear)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if i < options.count - 1 { Rectangle().fill(md.outline).frame(width: 1) }
            }
        }
        .clipShape(Capsule()).overlay(Capsule().stroke(md.outline, lineWidth: 1)).fixedSize(horizontal: false, vertical: true)
    }
}

struct Chip: View {
    @Environment(\.md) var md
    let title: String
    let selected: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if selected { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)) }
                Text(title).font(.system(size: 12, weight: .medium))
            }
            .padding(.horizontal, 12).frame(height: 30)
            .foregroundStyle(selected ? md.onSecondaryContainer : md.onSurfaceVariant)
            .background(selected ? md.secondaryContainer : .clear, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(selected ? .clear : md.outlineVariant))
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
}

/// M3-style switch row used throughout Settings.
struct ToggleRow: View {
    @Environment(\.md) var md
    let title: String
    var subtitle: String? = nil
    @Binding var isOn: Bool
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(md.onSurface)
                if let subtitle { Text(subtitle).font(.caption).foregroundStyle(md.onSurfaceVariant) }
            }
            Spacer()
            Toggle("", isOn: $isOn).toggleStyle(.switch).tint(md.primary).labelsHidden()
        }
        .padding(.vertical, 6)
    }
}

struct TextFieldPill: View {
    @Environment(\.md) var md
    let placeholder: String
    @Binding var text: String
    var icon: String? = nil
    var onSubmit: () -> Void = {}
    var body: some View {
        HStack(spacing: 8) {
            if let icon { Image(systemName: icon).foregroundStyle(md.onSurfaceVariant) }
            TextField(placeholder, text: $text).textFieldStyle(.plain).foregroundStyle(md.onSurface).onSubmit(onSubmit)
        }
        .padding(.horizontal, 14).frame(height: 38)
        .background(md.surfaceHighest, in: Capsule())
    }
}

struct CircleCheck: View {
    let done: Bool
    let color: Color
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().stroke(color, lineWidth: 2).frame(width: 18, height: 18)
                if done {
                    Circle().fill(color).frame(width: 18, height: 18)
                    Image(systemName: "checkmark").font(.system(size: 9, weight: .heavy)).foregroundStyle(.white)
                }
            }.contentShape(Circle())
        }
        .buttonStyle(.plain).accessibilityLabel(done ? "Mark as not done" : "Mark as done")
    }
}

struct Avatar: View {
    /// Decoded photos by their stored text, so the JPEG is not decoded again on every redraw.
    private static let cache: NSCache<NSString, NSImage> = { let c = NSCache<NSString, NSImage>(); c.countLimit = 4; return c }()
    static func decoded(_ b64: String) -> NSImage? {
        guard !b64.isEmpty else { return nil }
        if let i = cache.object(forKey: b64 as NSString) { return i }
        guard let data = Data(base64Encoded: b64), let img = NSImage(data: data) else { return nil }
        cache.setObject(img, forKey: b64 as NSString)
        return img
    }

    @Environment(\.md) var md
    let profile: Profile
    var size: CGFloat = 30
    var body: some View {
        Group {
            if let img = Self.decoded(profile.avatarJpegB64) {
                Image(nsImage: img).resizable().scaledToFill()
            } else {
                Group {
                    if profile.username.trimmingCharacters(in: .whitespaces).isEmpty { Image(systemName: "person.fill") }
                    else { Text(String(profile.username.trimmingCharacters(in: .whitespaces).prefix(1)).uppercased()) }
                }
                    .font(.system(size: size * 0.45, weight: .semibold))
                    .foregroundStyle(md.onPrimaryContainer)
                    .frame(maxWidth: .infinity, maxHeight: .infinity).background(md.primaryContainer)
            }
        }
        .frame(width: size, height: size).clipShape(Circle())
    }
}

let courseColors = ["#80CBC4", "#F48FB1", "#90CAF9", "#FFCC80", "#A5D6A7", "#CE93D8", "#EF9A9A", "#B0BEC5", "#FFF59D", "#80DEEA"]

/// The five quick course colors, shown by name (no hex codes).
let quickCourseColors: [(name: String, hex: String)] = [
    ("Teal", "#80CBC4"), ("Pink", "#F48FB1"), ("Blue", "#90CAF9"), ("Orange", "#FFCC80"), ("Purple", "#CE93D8"),
]

/// Five color circles plus "+" for any color (the macOS color picker). A custom color shows as a sixth circle.
struct ColorSwatches: View {
    @Environment(\.md) var md
    let selection: String
    let pick: (String) -> Void
    var size: CGFloat = 22
    var body: some View {
        let custom = !quickCourseColors.contains { $0.hex.caseInsensitiveCompare(selection) == .orderedSame }
        HStack(spacing: 8) {
            ForEach(quickCourseColors, id: \.hex) { c in circle(c.hex, name: c.name) }
            if custom && !selection.isEmpty { circle(selection, name: "Custom color") }
            Button {
                ColorPanelBridge.shared.open(initial: selection) { hex in pick(hex) }
            } label: {
                Image(systemName: "plus").font(.system(size: size * 0.5, weight: .semibold)).foregroundStyle(md.onSurfaceVariant)
                    .frame(width: size, height: size)
                    .overlay(Circle().strokeBorder(md.outline, style: StrokeStyle(lineWidth: 1.2, dash: [3, 2])))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain).help("Pick any color").accessibilityLabel("Pick any color")
        }
    }
    func circle(_ hex: String, name: String) -> some View {
        let on = hex.caseInsensitiveCompare(selection) == .orderedSame
        return Button { pick(hex) } label: {
            Circle().fill(Color(hex: hex)).frame(width: size, height: size)
                .overlay(Circle().strokeBorder(md.onSurface, lineWidth: on ? 2 : 0).padding(-3))
                .overlay { if on { Image(systemName: "checkmark").font(.system(size: size * 0.42, weight: .bold)).foregroundStyle(.black.opacity(0.6)) } }
                .contentShape(Circle())
        }
        .buttonStyle(.plain).help(name).accessibilityLabel(name)
    }
}

/// Opens the shared macOS color panel and reports the chosen color as hex (debounced while dragging).
final class ColorPanelBridge: NSObject {
    static let shared = ColorPanelBridge()
    private var onPick: ((String) -> Void)?
    private var pending: DispatchWorkItem?
    func open(initial hex: String, onPick: @escaping (String) -> Void) {
        self.onPick = onPick
        let p = NSColorPanel.shared
        p.showsAlpha = false
        p.setTarget(self)
        p.setAction(#selector(changed(_:)))
        p.color = NSColor(Color(hex: hex.isEmpty ? "#80CBC4" : hex))
        p.makeKeyAndOrderFront(nil)
    }
    @objc private func changed(_ p: NSColorPanel) {
        guard let c = p.color.usingColorSpace(.sRGB) else { return }
        let hex = String(format: "#%02X%02X%02X", Int(round(c.redComponent * 255)), Int(round(c.greenComponent * 255)), Int(round(c.blueComponent * 255)))
        pending?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.onPick?(hex) }
        pending = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: w)
    }
}

func dueLabel(_ t: StudyTask) -> String? {
    guard let d = t.due else { return nil }
    let cal = DateUtil.cal
    if cal.isDateInToday(d) { return "Today" }
    if cal.isDateInTomorrow(d) { return "Tomorrow" }
    if cal.isDateInYesterday(d) { return "Yesterday" }
    let f = DateFormatter()
    f.dateFormat = cal.isDate(d, equalTo: Date(), toGranularity: .year) ? "MMM d" : "MMM d, yyyy"
    return f.string(from: d)
}
