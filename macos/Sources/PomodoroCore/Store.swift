// Local-first SQLite store (schema in docs/PROTOCOL.md §1).
import Foundation
import SQLite3

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

public struct Peer: Equatable {
    public var deviceId: String
    public var name: String
    public var platform: String
    public var secret: Data
    public var lastHost: String?
    public var lastPort: UInt16?
    public var cursor: Int64
    public var lastSynced: Int64?
}

public final class Store: @unchecked Sendable {
    private var db: OpaquePointer?
    private let lock = NSRecursiveLock()
    public private(set) var deviceId: String = ""

    public static var defaultURL: URL {
        // CPOMO_DATA_DIR lets tests and demos run against a separate data folder.
        if let dir = ProcessInfo.processInfo.environment["CPOMO_DATA_DIR"], !dir.isEmpty {
            return URL(fileURLWithPath: dir).appendingPathComponent("pomodoro.sqlite3")
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("College Pomodoro/pomodoro.sqlite3")
    }

    public init(url: URL) throws {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard sqlite3_open(url.path, &db) == SQLITE_OK else { throw StoreError.open(url.path) }
        try exec("PRAGMA journal_mode=WAL;")
        // With WAL this stays crash-safe (no corruption); it just skips a disk flush per commit.
        try? exec("PRAGMA synchronous=NORMAL;")
        try? exec("PRAGMA busy_timeout=3000;")
        try exec("""
        CREATE TABLE IF NOT EXISTS records(
          tbl TEXT NOT NULL, id TEXT NOT NULL, updated_at INTEGER NOT NULL, origin TEXT NOT NULL,
          deleted INTEGER NOT NULL DEFAULT 0, data TEXT NOT NULL, seq INTEGER NOT NULL,
          PRIMARY KEY(tbl, id));
        CREATE INDEX IF NOT EXISTS records_seq ON records(seq);
        CREATE TABLE IF NOT EXISTS meta(key TEXT PRIMARY KEY, value TEXT NOT NULL);
        CREATE TABLE IF NOT EXISTS peers(
          device_id TEXT PRIMARY KEY, name TEXT NOT NULL, platform TEXT NOT NULL, secret TEXT NOT NULL,
          last_host TEXT, last_port INTEGER, cursor INTEGER NOT NULL DEFAULT 0, last_synced INTEGER);
        """)
        if let id = meta("device_id") {
            deviceId = id
        } else {
            deviceId = UUID().uuidString.lowercased()
            setMeta("device_id", deviceId)
        }
    }

    deinit { sqlite3_close(db) }

    enum StoreError: Error { case open(String), sql(String) }

    private func exec(_ sql: String) throws {
        var err: UnsafeMutablePointer<CChar>?
        if sqlite3_exec(db, sql, nil, nil, &err) != SQLITE_OK {
            let m = err.map { String(cString: $0) } ?? "?"
            sqlite3_free(err)
            throw StoreError.sql(m)
        }
    }

    /// Run a statement with bound values; `row` is called for each result row.
    @discardableResult
    private func query(_ sql: String, _ args: [Any?] = [], row: ((OpaquePointer) -> Void)? = nil) -> Bool {
        lock.lock(); defer { lock.unlock() }
        var st: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &st, nil) == SQLITE_OK else { return false }
        defer { sqlite3_finalize(st) }
        for (i, a) in args.enumerated() {
            let idx = Int32(i + 1)
            switch a {
            case nil: sqlite3_bind_null(st, idx)
            case let v as String: sqlite3_bind_text(st, idx, v, -1, SQLITE_TRANSIENT)
            case let v as Int64: sqlite3_bind_int64(st, idx, v)
            case let v as Int: sqlite3_bind_int64(st, idx, Int64(v))
            case let v as UInt16: sqlite3_bind_int64(st, idx, Int64(v))
            case let v as Bool: sqlite3_bind_int64(st, idx, v ? 1 : 0)
            default: sqlite3_bind_null(st, idx)
            }
        }
        while true {
            let rc = sqlite3_step(st)
            if rc == SQLITE_ROW { row?(st!) } else { return rc == SQLITE_DONE }
        }
    }

    private static func text(_ st: OpaquePointer, _ i: Int32) -> String? {
        guard let c = sqlite3_column_text(st, i) else { return nil }
        return String(cString: c)
    }

    public func meta(_ key: String) -> String? {
        var v: String?
        query("SELECT value FROM meta WHERE key=?1", [key]) { v = Store.text($0, 0) }
        return v
    }

    public func setMeta(_ key: String, _ value: String) {
        query("INSERT INTO meta(key,value) VALUES(?1,?2) ON CONFLICT(key) DO UPDATE SET value=excluded.value", [key, value])
    }

    public var maxSeq: Int64 { Int64(meta("seq") ?? "0") ?? 0 }

    private func write(_ r: Record) {
        lock.lock(); defer { lock.unlock() }
        let seq = maxSeq + 1
        setMeta("seq", String(seq))
        let json = (try? JSONSerialization.data(withJSONObject: r.data)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
        query("""
        INSERT INTO records(tbl,id,updated_at,origin,deleted,data,seq) VALUES(?1,?2,?3,?4,?5,?6,?7)
        ON CONFLICT(tbl,id) DO UPDATE SET updated_at=excluded.updated_at, origin=excluded.origin,
        deleted=excluded.deleted, data=excluded.data, seq=excluded.seq
        """, [r.table, r.id, r.updatedAt, r.origin, r.deleted, json, seq])
    }

    /// A local edit stamped with now and this device as origin.
    public func put(_ table: String, _ id: String, _ data: [String: Any]) {
        lock.lock(); defer { lock.unlock() }
        let prev = get(table, id)
        let ts = max(DateUtil.nowMs(), (prev?.updatedAt ?? -1) + 1)
        write(Record(table: table, id: id, updatedAt: ts, origin: deviceId, deleted: false, data: data))
    }

    public func save<T: RecordModel>(_ m: T) { put(T.table, m.id, m.dataDict) }

    public func delete(_ table: String, _ id: String) {
        lock.lock(); defer { lock.unlock() }
        guard var r = get(table, id) else { return }
        r.updatedAt = max(DateUtil.nowMs(), r.updatedAt + 1)
        r.origin = deviceId
        r.deleted = true
        write(r)
    }

    private static func record(_ st: OpaquePointer) -> Record {
        let data = Store.text(st, 5).flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] } ?? [:]
        return Record(table: text(st, 0) ?? "", id: text(st, 1) ?? "", updatedAt: sqlite3_column_int64(st, 2),
                      origin: text(st, 3) ?? "", deleted: sqlite3_column_int64(st, 4) != 0, data: data)
    }

    public func get(_ table: String, _ id: String) -> Record? {
        var r: Record?
        query("SELECT tbl,id,updated_at,origin,deleted,data FROM records WHERE tbl=?1 AND id=?2", [table, id]) { r = Store.record($0) }
        return r
    }

    public func all(_ table: String) -> [Record] {
        var out: [Record] = []
        query("SELECT tbl,id,updated_at,origin,deleted,data FROM records WHERE tbl=?1 AND deleted=0", [table]) { out.append(Store.record($0)) }
        return out
    }

    public func all<T: RecordModel>(_ type: T.Type) -> [T] { all(T.table).compactMap(T.from) }

    /// Before 1.4.1, deleting a course kept its items and only cleared their course, which left
    /// imported weeks stranded on the calendar. Runs once: deletes items that lost their course in
    /// the same moment a course was deleted (within 10 s). Items edited since are left alone.
    @discardableResult
    public func removeItemsOfDeletedCourses() -> Int {
        guard meta("cleanup_deleted_course_items") == nil else { return 0 }
        var deletedAt: [Int64] = []
        query("SELECT updated_at FROM records WHERE tbl='courses' AND deleted=1", []) { deletedAt.append(sqlite3_column_int64($0, 0)) }
        var n = 0
        for r in all("tasks") where (r.data["course_id"] == nil || r.data["course_id"] is NSNull)
            && deletedAt.contains(where: { abs($0 - r.updatedAt) < 10_000 }) {
            delete("tasks", r.id); n += 1
        }
        setMeta("cleanup_deleted_course_items", "\(n)")
        return n
    }

    public func changes(since: Int64) -> (rows: [Record], upto: Int64) {
        lock.lock(); defer { lock.unlock() }
        let upto = maxSeq
        var out: [Record] = []
        query("SELECT tbl,id,updated_at,origin,deleted,data FROM records WHERE seq>?1 AND seq<=?2 ORDER BY seq", [since, upto]) {
            out.append(Store.record($0))
        }
        return (out, upto)
    }

    /// Last-Write-Wins merge; returns true when local state changed.
    @discardableResult
    public func apply(_ incoming: Record) -> Bool {
        lock.lock(); defer { lock.unlock() }
        if let local = get(incoming.table, incoming.id) {
            let newer = incoming.updatedAt > local.updatedAt
                || (incoming.updatedAt == local.updatedAt
                    && Array(local.origin.utf8).lexicographicallyPrecedes(Array(incoming.origin.utf8)))
            if !newer { return false }
        }
        write(incoming)
        return true
    }

    /// Merges a batch of remote rows in one transaction: all of them or none land, and the disk is
    /// flushed once instead of once per row. Returns true if anything changed locally.
    public func applyAll(_ records: [Record]) -> Bool {
        guard !records.isEmpty else { return false }
        lock.lock(); defer { lock.unlock() }
        let tx = (try? exec("BEGIN IMMEDIATE;")) != nil
        var changed = false
        for r in records { changed = apply(r) || changed }
        if tx { try? exec("COMMIT;") }
        return changed
    }

    public func deleteStudyData() {
        for t in [Tables.semesters, Tables.courses, Tables.tasks, Tables.focusSessions] {
            for r in all(t) { delete(t, r.id) }
        }
    }

    public func exportJSON() -> Data {
        var tables: [String: Any] = [:]
        for t in Tables.all { tables[t] = all(t).map { $0.wire } }
        let o: [String: Any] = ["app": "College Pomodoro", "exported_at": DateUtil.nowMs(), "device_id": deviceId, "tables": tables]
        return (try? JSONSerialization.data(withJSONObject: o, options: [.prettyPrinted, .sortedKeys])) ?? Data()
    }

    // MARK: peers
    public func peers() -> [Peer] {
        var out: [Peer] = []
        query("SELECT device_id,name,platform,secret,last_host,last_port,cursor,last_synced FROM peers ORDER BY name") { st in
            let port = sqlite3_column_type(st, 5) == SQLITE_NULL ? nil : UInt16(truncatingIfNeeded: sqlite3_column_int64(st, 5))
            let synced = sqlite3_column_type(st, 7) == SQLITE_NULL ? nil : sqlite3_column_int64(st, 7)
            out.append(Peer(deviceId: Store.text(st, 0) ?? "", name: Store.text(st, 1) ?? "", platform: Store.text(st, 2) ?? "",
                            secret: Data(hex: Store.text(st, 3) ?? ""), lastHost: Store.text(st, 4), lastPort: port,
                            cursor: sqlite3_column_int64(st, 6), lastSynced: synced))
        }
        return out
    }

    public func peer(_ id: String) -> Peer? { peers().first { $0.deviceId == id } }

    public func savePeer(_ p: Peer) {
        query("""
        INSERT INTO peers(device_id,name,platform,secret,last_host,last_port,cursor,last_synced) VALUES(?1,?2,?3,?4,?5,?6,?7,?8)
        ON CONFLICT(device_id) DO UPDATE SET name=excluded.name, platform=excluded.platform, secret=excluded.secret,
        last_host=excluded.last_host, last_port=excluded.last_port, cursor=excluded.cursor, last_synced=excluded.last_synced
        """, [p.deviceId, p.name, p.platform, p.secret.hex, p.lastHost, p.lastPort, p.cursor, p.lastSynced])
    }

    public func removePeer(_ id: String) { query("DELETE FROM peers WHERE device_id=?1", [id]) }
}

extension Data {
    public init(hex: String) {
        var d = Data()
        var it = hex.makeIterator()
        while let a = it.next(), let b = it.next() {
            if let v = UInt8(String([a, b]), radix: 16) { d.append(v) }
        }
        self = d
    }
    public var hex: String { map { String(format: "%02x", $0) }.joined() }
}
