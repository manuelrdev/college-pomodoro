import AppKit
import PomodoroCore
import SwiftUI
import UniformTypeIdentifiers

/// Import a syllabus: copy the AI prompt, give it the PDF in any AI chat, import the JSON it returns.
struct SyllabusImportPanel: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.md) var md
    var compact = false
    var onImported: (SyllabusImport.Summary) -> Void = { _ in }
    @State private var copied = false
    @State private var result: String?
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            step(1, "Copy the AI prompt",
                 "It tells any AI (ChatGPT, Gemini, Claude, Copilot…) exactly how to turn a syllabus into a file this app can read.") {
                HStack(spacing: 8) {
                    PillButton(title: copied ? "Copied" : "Copy AI prompt", icon: copied ? "checkmark" : "doc.on.doc", kind: .tonal) { copyPrompt() }
                    PillButton(title: "Save as .md", icon: "square.and.arrow.down", kind: .text) { savePrompt() }
                }
            }
            step(2, "Ask the AI",
                 "Start a new chat, attach your syllabus PDF (one or several), paste the prompt and send. Save the JSON it answers with as a .json file — or just copy it.") { EmptyView() }
            step(3, "Import the result",
                 "Exams, midterms, finals and quizzes become Tests; everything else becomes Tasks, each on its due date. Importing the same file twice adds nothing.") {
                HStack(spacing: 8) {
                    PillButton(title: "Choose .json file…", icon: "folder") { chooseFile() }
                    PillButton(title: "Paste from clipboard", icon: "doc.on.clipboard", kind: .tonal) { pasteClipboard() }
                }
            }
            if let result {
                Label(result, systemImage: "checkmark.circle.fill").foregroundStyle(md.primary)
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(.opacity)
            }
            if let error {
                Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(md.error)
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(.opacity)
            }
        }
        .animation(.smooth, value: result)
        .animation(.smooth, value: error)
    }

    func step<C: View>(_ n: Int, _ title: String, _ text: String, @ViewBuilder _ c: () -> C) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Text("\(n)").font(.system(size: 14, weight: .bold)).foregroundStyle(md.onPrimaryContainer)
                .frame(width: 28, height: 28).background(md.primaryContainer, in: Circle())
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.system(size: 14, weight: .semibold))
                Text(text).font(.callout).foregroundStyle(md.onSurfaceVariant).fixedSize(horizontal: false, vertical: true)
                c()
            }
        }
    }

    func copyPrompt() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(SyllabusImport.prompt, forType: .string)
        copied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { copied = false }
    }

    func savePrompt() {
        let p = NSSavePanel()
        p.nameFieldStringValue = "College Pomodoro syllabus prompt.md"
        p.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
        guard p.runModal() == .OK, let url = p.url else { return }
        try? SyllabusImport.prompt.write(to: url, atomically: true, encoding: .utf8)
    }

    func chooseFile() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.json, .plainText]
        p.allowsMultipleSelection = true
        guard p.runModal() == .OK else { return }
        for url in p.urls {
            guard let text = try? String(contentsOf: url, encoding: .utf8) else { error = "Couldn't read \(url.lastPathComponent)."; return }
            run(text)
        }
    }

    func pasteClipboard() {
        guard let text = NSPasteboard.general.string(forType: .string), !text.isEmpty else {
            error = "The clipboard is empty. Copy the AI's JSON answer first."; result = nil; return
        }
        run(text)
    }

    func run(_ text: String) {
        do {
            let sum = try model.importSyllabus(text)
            result = sum.message; error = nil
            onImported(sum)
        } catch let e {
            error = e.localizedDescription; result = nil
        }
    }
}

struct SyllabusImportSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.md) var md
    @Environment(\.dismiss) var dismiss
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Import a syllabus").font(.system(size: 20, weight: .semibold))
                    Text("Put every assignment, exam and quiz on your calendar in one go.").foregroundStyle(md.onSurfaceVariant)
                }
                Spacer()
                IconButton(icon: "xmark", label: "Close import") { dismiss() }
            }
            SyllabusImportPanel()
            HStack {
                Spacer()
                PillButton(title: "Show Calendar", kind: .tonal) { model.selection = "calendar"; dismiss() }
            }
        }
        .padding(28).frame(width: 620)
        .foregroundStyle(md.onSurface)
        .background(md.surfaceHigh)
    }
}
