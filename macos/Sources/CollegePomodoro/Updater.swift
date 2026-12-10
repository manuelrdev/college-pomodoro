// "Check update": reads the latest GitHub release of manuelrdev/college-pomodoro,
// downloads CollegePomodoro-macos.zip, verifies SHA256SUMS.txt, swaps the .app and relaunches.
import AppKit
import PomodoroCore
import CryptoKit
import Foundation

enum UpdateConfig {
    static let repo = "manuelrdev/college-pomodoro"
    static let asset = "CollegePomodoro-macos.zip"
    static let bundleId = "dev.manuelr.college-pomodoro"
}

struct AppRelease {
    let version: String
    let assetURL: URL
    let sumsURL: URL?
}

@MainActor
final class Updater: ObservableObject {
    @Published var status = "Your data is kept when the app updates."
    @Published var available: AppRelease?
    @Published var busy = false

    static var currentVersion: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0" }

    static func parts(_ v: String) -> [Int] {
        let s = v.hasPrefix("v") ? String(v.dropFirst()) : v
        return s.split(whereSeparator: { $0 == "." || $0 == "-" }).prefix(3).map { Int($0) ?? 0 } + [0, 0, 0]
    }
    static func isNewer(_ remote: String, than current: String) -> Bool {
        Array(parts(current).prefix(3)).lexicographicallyPrecedes(Array(parts(remote).prefix(3)))
    }

    private func request(_ url: URL) -> URLRequest {
        var r = URLRequest(url: url, timeoutInterval: 60)
        r.setValue("CollegePomodoro-Updater", forHTTPHeaderField: "User-Agent")
        r.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        return r
    }

    /// `manual` reports "up to date" and errors; the launch check only announces new versions.
    func check(manual: Bool, announce: @escaping (String) -> Void = { _ in }) async {
        busy = true
        defer { busy = false }
        if manual { status = "Checking GitHub for updates…" }
        do {
            let url = URL(string: "https://api.github.com/repos/\(UpdateConfig.repo)/releases/latest")!
            let (data, resp) = try await URLSession.shared.data(for: request(url))
            if (resp as? HTTPURLResponse)?.statusCode == 404 { if manual { status = "No releases have been published yet." }; return }
            guard let o = try JSONSerialization.jsonObject(with: data) as? [String: Any], let tag = o["tag_name"] as? String else {
                throw SyncError("GitHub returned an unexpected answer.")
            }
            let current = Self.currentVersion
            guard Self.isNewer(tag, than: current) else {
                available = nil
                if manual { status = "You're up to date (version \(current))." }
                return
            }
            let assets = (o["assets"] as? [[String: Any]]) ?? []
            func find(_ n: String) -> URL? { assets.first { $0["name"] as? String == n }.flatMap { ($0["browser_download_url"] as? String).flatMap(URL.init) } }
            guard let asset = find(UpdateConfig.asset) else { throw SyncError("Release \(tag) has no Mac download yet. Try again in a few minutes.") }
            let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
            available = AppRelease(version: version, assetURL: asset, sumsURL: find("SHA256SUMS.txt"))
            status = "Version \(version) is available (you have \(current))."
            if !manual { announce("College Pomodoro \(version) is available — Settings → About → Update & restart.") }
        } catch {
            if manual { status = "Could not check for updates: \(error.localizedDescription)" }
        }
    }

    func install() async {
        guard let rel = available else { return }
        let appURL = Bundle.main.bundleURL
        guard appURL.pathExtension == "app" else { status = "Updates install only into the packaged College Pomodoro.app."; return }
        busy = true
        status = "Downloading version \(rel.version)…"
        do {
            let (zip, _) = try await URLSession.shared.data(for: request(rel.assetURL))
            if let sums = rel.sumsURL {
                let (s, _) = try await URLSession.shared.data(for: request(sums))
                let line = String(decoding: s, as: UTF8.self).split(separator: "\n").first { $0.hasSuffix(UpdateConfig.asset) }
                guard let expected = line?.split(separator: " ").first else { throw SyncError("SHA256SUMS.txt has no entry for the Mac download.") }
                let got = SHA256.hash(data: zip).map { String(format: "%02x", $0) }.joined()
                guard got.lowercased() == expected.lowercased() else { throw SyncError("The download did not match its published checksum; nothing was changed.") }
            }
            let work = FileManager.default.temporaryDirectory.appendingPathComponent("cpomo-update-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
            let zipURL = work.appendingPathComponent(UpdateConfig.asset)
            try zip.write(to: zipURL)
            try run("/usr/bin/ditto", ["-x", "-k", zipURL.path, work.appendingPathComponent("x").path])
            let newApp = work.appendingPathComponent("x/College Pomodoro.app")
            guard Bundle(url: newApp)?.bundleIdentifier == UpdateConfig.bundleId else { throw SyncError("The download is not a College Pomodoro app; nothing was changed.") }
            // Swap after this process exits, roll back on failure, then relaunch. Data in
            // ~/Library/Application Support is not touched.
            let script = work.appendingPathComponent("swap.sh")
            let dest = appURL.path.replacingOccurrences(of: "'", with: "'\\''")
            let src = newApp.path.replacingOccurrences(of: "'", with: "'\\''")
            try """
            #!/bin/sh
            while kill -0 \(ProcessInfo.processInfo.processIdentifier) 2>/dev/null; do sleep 0.3; done
            rm -rf '\(dest).old'
            if mv '\(dest)' '\(dest).old' && mv '\(src)' '\(dest)'; then rm -rf '\(dest).old'; else mv '\(dest).old' '\(dest)'; fi
            xattr -dr com.apple.quarantine '\(dest)' 2>/dev/null
            open '\(dest)'
            """.write(to: script, atomically: true, encoding: .utf8)
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/bin/sh")
            p.arguments = [script.path]
            try p.run()
            status = "Restarting into version \(rel.version)…"
            // An open sheet (Settings) can make AppKit ignore terminate; the swap script
            // waits for this process to exit, so make sure it does. Data is already on disk.
            NSApp.terminate(nil)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { exit(0) }
        } catch {
            busy = false
            status = error.localizedDescription
        }
    }

    private func run(_ tool: String, _ args: [String]) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        try p.run()
        p.waitUntilExit()
        if p.terminationStatus != 0 { throw SyncError("Could not unpack the update.") }
    }
}
