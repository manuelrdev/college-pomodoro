// Folder-based cloud sync (docs/PROTOCOL.md §5): works across any network through a folder that
// iCloud Drive or Google Drive (desktop app) keeps in step between computers. Each device writes
// only its own snapshot file, so the cloud service never sees two writers on one file; every
// device merges the others' snapshots with the usual Last-Write-Wins rule.
import Foundation

public enum CloudProvider: String, CaseIterable, Sendable { case none, icloud, gdrive, folder }

public struct CloudDevice: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let platform: String
    public let updatedAt: Int64
    public let isThis: Bool
}

public enum CloudStatus: Equatable, Sendable {
    case notConnected, syncing, synced(Int64), issue(String)
}

public final class CloudSync: @unchecked Sendable {
    public static let folderName = "College Pomodoro Sync"
    public static let format = 1

    public let store: Store
    public let platform: String
    public var deviceName: () -> String
    public var onEvent: (SyncEvent) -> Void = { _ in }
    private let q = DispatchQueue(label: "cpomo.cloud.state")
    private var _status: CloudStatus = .notConnected
    private var _devices: [CloudDevice] = []
    private var dirtyAt: Date?
    private var running = false
    private let fm = FileManager.default

    public init(store: Store, platform: String, deviceName: @escaping () -> String) {
        self.store = store; self.platform = platform; self.deviceName = deviceName
    }

    // MARK: configuration (device-local, kept in `meta`, never synced)

    public var provider: CloudProvider { CloudProvider(rawValue: store.meta("cloud_provider") ?? "") ?? .none }
    /// The folder the user picked or that was detected; the sync data lives in `<root>/College Pomodoro Sync`.
    public var root: URL? { store.meta("cloud_root").flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0) } }
    public var syncFolder: URL? { root?.appendingPathComponent(Self.folderName, isDirectory: true) }
    public var status: CloudStatus { q.sync { _status } }
    public var devices: [CloudDevice] { q.sync { _devices } }

    public static var iCloudDriveRoot: URL? {
        let u = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs", isDirectory: true)
        return FileManager.default.fileExists(atPath: u.path) ? u : nil
    }

    /// Google Drive for desktop: ~/Library/CloudStorage/GoogleDrive-<account>/My Drive.
    public static var googleDriveRoots: [URL] {
        let base = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/CloudStorage", isDirectory: true)
        let items = (try? FileManager.default.contentsOfDirectory(at: base, includingPropertiesForKeys: nil)) ?? []
        return items.filter { $0.lastPathComponent.hasPrefix("GoogleDrive-") }.map { d in
            for name in ["My Drive", "Meine Ablage", "Mi unidad", "Mon Drive", "Meu Drive", "Il mio Drive"] {
                let m = d.appendingPathComponent(name, isDirectory: true)
                if FileManager.default.fileExists(atPath: m.path) { return m }
            }
            return d
        }
    }

    public func connect(_ p: CloudProvider, root: URL) throws {
        let folder = root.appendingPathComponent(Self.folderName, isDirectory: true).appendingPathComponent("devices", isDirectory: true)
        do { try fm.createDirectory(at: folder, withIntermediateDirectories: true) } catch {
            throw SyncError("Can't use that folder: \(error.localizedDescription)")
        }
        store.setMeta("cloud_provider", p.rawValue)
        store.setMeta("cloud_root", root.path)
        store.setMeta("cloud_written_seq", "0")
        syncNow()
    }

    public func disconnect() {
        store.setMeta("cloud_provider", CloudProvider.none.rawValue)
        store.setMeta("cloud_root", "")
        q.sync { _status = .notConnected; _devices = [] }
        onEvent(.statusChanged)
    }

    // MARK: running

    public func start() {
        q.sync { running = true }
        Task.detached { [weak self] in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            self?.cycle(force: true)
            var last = Date()
            while let self, self.q.sync(execute: { self.running }) {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                let dirty = self.q.sync { self.dirtyAt }
                if let d = dirty, Date().timeIntervalSince(d) > 2 {
                    self.q.sync { self.dirtyAt = nil }
                    self.cycle(force: false); last = Date()
                } else if Date().timeIntervalSince(last) > 15 {
                    self.cycle(force: false); last = Date()
                }
            }
        }
    }

    public func markDirty() { q.sync { if dirtyAt == nil { dirtyAt = Date() } } }
    public func syncNow() { Task.detached { [weak self] in self?.cycle(force: true) } }

    private let cycleLock = NSLock()
    /// Other devices' snapshot files as last read (modification date and size), with what they said.
    /// An unchanged file is not read and parsed again on every pass. Guarded by `cycleLock`.
    private var fileCache: [String: (modified: Date, size: Int, device: CloudDevice)] = [:]

    /// Read everyone else's snapshot (merging what is newer), then write ours if anything changed.
    func cycle(force: Bool) {
        guard provider != .none, let folder = syncFolder?.appendingPathComponent("devices", isDirectory: true) else {
            q.sync { _status = .notConnected }; return
        }
        cycleLock.lock(); defer { cycleLock.unlock() }
        if force { q.sync { _status = .syncing }; onEvent(.statusChanged) }
        guard fm.fileExists(atPath: folder.path) || (try? fm.createDirectory(at: folder, withIntermediateDirectories: true)) != nil else {
            setIssue("Sync folder is unavailable"); return
        }
        var changed = false
        var devs: [CloudDevice] = []
        let names = (try? fm.contentsOfDirectory(atPath: folder.path)) ?? []
        for name in names {
            // iCloud "optimised storage" leaves `.name.json.icloud` placeholders: ask for the download.
            if name.hasPrefix("."), name.hasSuffix(".icloud") {
                let real = String(name.dropFirst().dropLast(".icloud".count))
                try? fm.startDownloadingUbiquitousItem(at: folder.appendingPathComponent(real))
                continue
            }
            guard name.hasSuffix(".json") else { continue }
            let id = String(name.dropLast(5))
            if id == store.deviceId { continue }
            let url = folder.appendingPathComponent(name)
            let attrs = try? fm.attributesOfItem(atPath: url.path)
            let modified = attrs?[.modificationDate] as? Date ?? .distantPast, size = (attrs?[.size] as? NSNumber)?.intValue ?? -1
            if !force, let c = fileCache[id], c.modified == modified, c.size == size { devs.append(c.device); continue }
            guard let data = try? Data(contentsOf: url),
                  let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
            let upd = (o["updated_at"] as? NSNumber)?.int64Value ?? 0
            let dev = CloudDevice(id: id, name: o["device_name"] as? String ?? "Device", platform: o["platform"] as? String ?? "",
                                  updatedAt: upd, isThis: false)
            devs.append(dev)
            fileCache[id] = (modified, size, dev)
            let seenKey = "cloud_seen_\(id)"
            if !force, Int64(store.meta(seenKey) ?? "") == upd { continue }
            let records = ((o["rows"] as? [[String: Any]]) ?? []).compactMap(Record.init(wire:)).filter { Tables.all.contains($0.table) }
            changed = store.applyAll(records) || changed
            store.setMeta(seenKey, String(upd))
        }
        let now = DateUtil.nowMs()
        let mine = folder.appendingPathComponent("\(store.deviceId).json")
        let seq = store.maxSeq
        if force || changed || Int64(store.meta("cloud_written_seq") ?? "") != seq || !fm.fileExists(atPath: mine.path) {
            let rows = store.changes(since: 0).rows.map(\.wire)
            let o: [String: Any] = ["format": Self.format, "app": "College Pomodoro", "device_id": store.deviceId,
                                    "device_name": deviceName(), "platform": platform, "updated_at": now, "rows": rows]
            do {
                let data = try JSONSerialization.data(withJSONObject: o)
                // Write a temporary file, flush it to disk, then rename it over the old snapshot in one step:
                // other devices see either the old file or the new one, never a half-written or missing file.
                let tmp = folder.appendingPathComponent(".\(store.deviceId).tmp")
                try data.write(to: tmp)
                if let h = try? FileHandle(forWritingTo: tmp) { try? h.synchronize(); try? h.close() }
                guard rename(tmp.path, mine.path) == 0 else { throw SyncError("rename failed (\(errno))") }
                store.setMeta("cloud_written_seq", String(seq))
            } catch {
                setIssue("Can't write to the sync folder"); return
            }
        }
        devs.insert(CloudDevice(id: store.deviceId, name: deviceName(), platform: platform, updatedAt: now, isThis: true), at: 0)
        store.setMeta("cloud_last_sync", String(now))
        q.sync { _status = .synced(now); _devices = devs }
        if changed { onEvent(.dataChanged) }
        onEvent(.statusChanged)
    }

    private func setIssue(_ m: String) {
        q.sync { _status = .issue(m) }
        onEvent(.statusChanged)
    }
}
