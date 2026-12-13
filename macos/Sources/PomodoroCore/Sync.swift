// Wi‑Fi pairing + encrypted delta sync with the Windows app (docs/PROTOCOL.md),
// built on Network.framework (Bonjour advertise/browse, TCP).
import CryptoKit
import Foundation
import Network

public enum SyncEvent { case dataChanged, statusChanged, paired(String), pairingFailed(String) }

public struct SyncError: LocalizedError {
    public let message: String
    public init(_ m: String) { message = m }
    public var errorDescription: String? { message }
}

/// A framed TCP connection (4-byte big-endian length prefix).
final class FramedConnection: @unchecked Sendable {
    let conn: NWConnection
    private let queue = DispatchQueue(label: "cpomo.conn")

    init(_ conn: NWConnection) { self.conn = conn }

    func start(timeout: TimeInterval = 5) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            let lock = NSLock()
            var done = false
            /// Returns false if the attempt was already settled (connected, failed or timed out).
            let finish: (Result<Void, Error>) -> Bool = { r in
                lock.lock(); defer { lock.unlock() }
                if done { return false }
                done = true
                cont.resume(with: r)
                return true
            }
            conn.stateUpdateHandler = { [weak self] state in
                switch state {
                case .ready: _ = finish(.success(()))
                case .failed(let e): _ = finish(.failure(e))
                case .waiting(let e): _ = finish(.failure(e)); self?.conn.cancel()
                case .cancelled: _ = finish(.failure(SyncError("connection cancelled")))
                default: break
                }
            }
            conn.start(queue: queue)
            queue.asyncAfter(deadline: .now() + timeout) { [weak self] in
                // Only a connection that never got through is cancelled; a live sync is left alone.
                if finish(.failure(SyncError("timed out connecting"))) { self?.conn.cancel() }
            }
        }
    }

    func send(_ d: Data) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            conn.send(content: d, completion: .contentProcessed { e in
                if let e { cont.resume(throwing: e) } else { cont.resume() }
            })
        }
    }

    func receive(exactly n: Int) async throws -> Data {
        var out = Data()
        while out.count < n {
            let chunk: Data = try await withCheckedThrowingContinuation { cont in
                conn.receive(minimumIncompleteLength: 1, maximumLength: n - out.count) { data, _, complete, err in
                    if let err { cont.resume(throwing: err) }
                    else if let data, !data.isEmpty { cont.resume(returning: data) }
                    else if complete { cont.resume(throwing: SyncError("connection closed")) }
                    else { cont.resume(returning: Data()) }
                }
            }
            out.append(chunk)
        }
        return out
    }

    func writeFrame(_ payload: Data) async throws {
        var len = UInt32(payload.count).bigEndian
        var d = Data(bytes: &len, count: 4)
        d.append(payload)
        try await send(d)
    }

    func readFrame(timeout: TimeInterval = 30) async throws -> Data {
        let timer = DispatchWorkItem { [weak self] in self?.conn.cancel() }
        queue.asyncAfter(deadline: .now() + timeout, execute: timer)
        defer { timer.cancel() }
        let lenData = try await receive(exactly: 4)
        let n = Int(lenData.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }.bigEndian)
        guard n <= 16 * 1024 * 1024 else { throw SyncError("frame too large") }
        return n == 0 ? Data() : try await receive(exactly: n)
    }

    func sendJSON(_ o: [String: Any]) async throws { try await writeFrame(try JSONSerialization.data(withJSONObject: o)) }

    func recvJSON() async throws -> [String: Any] {
        guard let o = try JSONSerialization.jsonObject(with: try await readFrame()) as? [String: Any] else { throw SyncError("bad message") }
        return o
    }

    var remoteHostPort: (String, UInt16)? {
        if case .hostPort(let h, let p) = conn.currentPath?.remoteEndpoint {
            var host = "\(h)"
            if let pct = host.firstIndex(of: "%") { host = String(host[..<pct]) }
            return (host, p.rawValue)
        }
        return nil
    }

    func cancel() { conn.cancel() }
}

/// Per-direction ChaCha20-Poly1305 channel with counter nonces.
struct SecureChannel {
    let tx: Data, rx: Data
    var txN: UInt64 = 0, rxN: UInt64 = 0
    mutating func send(_ c: FramedConnection, _ o: [String: Any]) async throws {
        let sealed = PairCrypto.seal(key: tx, counter: txN, try JSONSerialization.data(withJSONObject: o))
        txN += 1
        try await c.writeFrame(sealed)
    }
    mutating func recv(_ c: FramedConnection) async throws -> [String: Any] {
        guard let plain = PairCrypto.open(key: rx, counter: rxN, try await c.readFrame()) else { throw SyncError("decrypt failed") }
        rxN += 1
        guard let o = try JSONSerialization.jsonObject(with: plain) as? [String: Any] else { throw SyncError("bad message") }
        return o
    }
}

public struct DiscoveredDevice: Identifiable, Equatable {
    public var id: String
    public var name: String
    public var endpoint: NWEndpoint
}

public final class SyncService: @unchecked Sendable {
    public static let defaultPort: UInt16 = 47821
    public static let serviceType = "_cpomo._tcp"
    public static let platform = "macos"

    public let store: Store
    public var onEvent: (SyncEvent) -> Void
    private let q = DispatchQueue(label: "cpomo.sync.state")
    private var listener: NWListener?
    private var browser: NWBrowser?
    private var _discovered: [String: DiscoveredDevice] = [:]
    private var pairing: (code: String, expires: Date)?
    private var _online = false
    private var _lastError: String?
    private var dirtyAt: Date?
    private var syncing = false
    /// Paired devices that could not be reached: consecutive failures and when to try again on our own.
    private var backoff: [String: (failures: Int, retryAt: Date)] = [:]
    public private(set) var port: UInt16 = 0

    public init(store: Store, onEvent: @escaping (SyncEvent) -> Void = { _ in }) {
        self.store = store
        self.onEvent = onEvent
    }

    public var deviceId: String { store.deviceId }
    public var deviceName: String {
        get { store.meta("device_name") ?? Host.current().localizedName ?? "Mac" }
        set { store.setMeta("device_name", newValue) }
    }
    public var isOnline: Bool { q.sync { _online } }
    public var lastError: String? { q.sync { _lastError } }
    public var discovered: [DiscoveredDevice] { q.sync { _discovered.values.filter { $0.id != deviceId }.sorted { $0.name < $1.name } } }
    public var peers: [Peer] { store.peers() }
    public var lastSynced: Int64? { peers.compactMap(\.lastSynced).max() }

    // MARK: lifecycle

    public func start() {
        startListener(port: Self.defaultPort)
        startBrowser()
        Task.detached { [weak self] in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            await self?.syncAll()
            var lastFull = Date()
            while let self {
                try? await Task.sleep(nanoseconds: 500_000_000)
                let dirty = self.q.sync { self.dirtyAt }
                if let d = dirty, Date().timeIntervalSince(d) > 2 {
                    self.q.sync { self.dirtyAt = nil }
                    await self.syncAll(automatic: true); lastFull = Date()
                } else if Date().timeIntervalSince(lastFull) > 30 {
                    await self.syncAll(automatic: true); lastFull = Date()
                }
            }
        }
    }

    private func startListener(port: UInt16) {
        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        let nwPort = port == 0 ? NWEndpoint.Port.any : NWEndpoint.Port(rawValue: port)!
        guard let l = try? NWListener(using: params, on: nwPort) else {
            if port != 0 { startListener(port: 0) }
            return
        }
        l.service = NWListener.Service(name: deviceName, type: Self.serviceType, domain: nil,
                                       txtRecord: NWTXTRecord(["id": deviceId, "v": "1"]))
        l.stateUpdateHandler = { [weak self] st in
            guard let self else { return }
            switch st {
            case .ready: self.port = l.port?.rawValue ?? 0; self.onEvent(.statusChanged)
            case .failed:
                l.cancel()
                if port != 0 { self.startListener(port: 0) } else { self.q.sync { self._lastError = "Cannot listen for sync connections" } }
            default: break
            }
        }
        l.newConnectionHandler = { [weak self] c in
            let fc = FramedConnection(c)
            Task.detached { [weak self] in
                do {
                    try await fc.start()
                    try await self?.handleIncoming(fc)
                } catch { NSLog("cpomo incoming: \(error)") }
                fc.cancel()
            }
        }
        l.start(queue: DispatchQueue(label: "cpomo.listener"))
        listener = l
    }

    private func startBrowser() {
        let b = NWBrowser(for: .bonjourWithTXTRecord(type: Self.serviceType, domain: nil), using: .tcp)
        b.browseResultsChangedHandler = { [weak self] results, _ in
            guard let self else { return }
            var found: [String: DiscoveredDevice] = [:]
            for r in results {
                guard case .bonjour(let txt) = r.metadata, let id = txt["id"] else { continue }
                var name = id
                if case .service(let n, _, _, _) = r.endpoint { name = n }
                found[id] = DiscoveredDevice(id: id, name: name, endpoint: r.endpoint)
            }
            // A device that shows up on this network again is worth trying right away.
            self.q.sync {
                for id in found.keys where self._discovered[id] == nil { self.backoff[id] = nil }
                self._discovered = found
            }
            self.onEvent(.statusChanged)
        }
        b.start(queue: DispatchQueue(label: "cpomo.browser"))
        browser = b
    }

    public func markDirty() { q.sync { if dirtyAt == nil { dirtyAt = Date() } } }

    // MARK: pairing (host)

    public func openPairing() -> String {
        let code = PairCrypto.generateCode()
        q.sync { pairing = (code, Date().addingTimeInterval(180)) }
        return code
    }
    public func closePairing() { q.sync { pairing = nil } }
    public var pairingCode: (code: String, secondsLeft: Int)? {
        q.sync {
            guard let p = pairing else { return nil }
            let left = Int(p.expires.timeIntervalSinceNow)
            return left > 0 ? (p.code, left) : nil
        }
    }

    private func handleIncoming(_ c: FramedConnection) async throws {
        let first = try await c.recvJSON()
        switch first["type"] as? String {
        case "pair_hello": try await hostPairing(c, first)
        case "hello": try await respondSync(c, first)
        default: throw SyncError("unknown message")
        }
    }

    private func b64(_ o: [String: Any], _ k: String) throws -> Data {
        guard let s = o[k] as? String, let d = Data(base64Encoded: s) else { throw SyncError("missing \(k)") }
        return d
    }

    private func hostPairing(_ c: FramedConnection, _ hello: [String: Any]) async throws {
        guard let code = pairingCode?.code else {
            try await c.sendJSON(["type": "error", "message": "pairing_closed"])
            return
        }
        let pkJ = try b64(hello, "public_key"), nonceJ = try b64(hello, "nonce")
        guard let idJ = hello["device_id"] as? String else { throw SyncError("device_id") }
        let sk = Curve25519.KeyAgreement.PrivateKey()
        let pk = sk.publicKey.rawRepresentation
        let nonceH = PairCrypto.randomBytes(16)
        try await c.sendJSON(["type": "pair_hello", "device_id": deviceId, "device_name": deviceName, "platform": Self.platform, "port": Int(port),
                              "public_key": pk.base64EncodedString(), "nonce": nonceH.base64EncodedString()])
        let proofMsg = try await c.recvJSON()
        let kc = PairCrypto.codeKey(code, nonceJ: nonceJ, nonceH: nonceH)
        let t = PairCrypto.transcript(pkJ: pkJ, pkH: pk, nonceJ: nonceJ, nonceH: nonceH, idJ: idJ, idH: deviceId)
        let ok = (proofMsg["type"] as? String) == "pair_proof" && PairCrypto.verify(kc, role: "J", t, (try? b64(proofMsg, "proof")) ?? Data())
        guard ok else {
            closePairing()
            try await c.sendJSON(["type": "error", "message": "wrong_code"])
            onEvent(.pairingFailed("The code entered on the other device was wrong. Open pairing again for a new code."))
            return
        }
        try await c.sendJSON(["type": "pair_proof", "proof": PairCrypto.proof(kc, role: "H", t).base64EncodedString()])
        let ss = try sk.sharedSecretFromKeyAgreement(with: Curve25519.KeyAgreement.PublicKey(rawRepresentation: pkJ))
        let name = hello["device_name"] as? String ?? "Device"
        store.savePeer(Peer(deviceId: idJ, name: name, platform: hello["platform"] as? String ?? "unknown",
                            secret: PairCrypto.pairSecret(shared: ss, kc: kc, t), lastHost: c.remoteHostPort?.0,
                            lastPort: (hello["port"] as? NSNumber).map { UInt16(truncatingIfNeeded: $0.intValue) }.flatMap { $0 > 0 ? $0 : nil },
                            cursor: 0, lastSynced: nil))
        closePairing()
        onEvent(.paired(name))
    }

    // MARK: pairing (joiner)

    public func join(endpoint: NWEndpoint, code: String) async throws -> String {
        let c = FramedConnection(NWConnection(to: endpoint, using: .tcp))
        defer { c.cancel() }
        do { try await c.start() } catch { throw SyncError("Cannot reach that device: \(error.localizedDescription)") }
        let sk = Curve25519.KeyAgreement.PrivateKey()
        let pk = sk.publicKey.rawRepresentation
        let nonceJ = PairCrypto.randomBytes(16)
        try await c.sendJSON(["type": "pair_hello", "device_id": deviceId, "device_name": deviceName, "platform": Self.platform, "port": Int(port),
                              "public_key": pk.base64EncodedString(), "nonce": nonceJ.base64EncodedString()])
        let h = try await c.recvJSON()
        if (h["type"] as? String) == "error" {
            throw SyncError((h["message"] as? String) == "pairing_closed"
                ? "That device is not in pairing mode. Click your name in the sidebar there, then Pair a device."
                : "Pairing refused: \(h["message"] as? String ?? "unknown")")
        }
        let pkH = try b64(h, "public_key"), nonceH = try b64(h, "nonce")
        guard let idH = h["device_id"] as? String else { throw SyncError("bad hello") }
        let name = h["device_name"] as? String ?? "Device"
        let kc = PairCrypto.codeKey(code, nonceJ: nonceJ, nonceH: nonceH)
        let t = PairCrypto.transcript(pkJ: pk, pkH: pkH, nonceJ: nonceJ, nonceH: nonceH, idJ: deviceId, idH: idH)
        try await c.sendJSON(["type": "pair_proof", "proof": PairCrypto.proof(kc, role: "J", t).base64EncodedString()])
        let r = try await c.recvJSON()
        guard (r["type"] as? String) == "pair_proof" else { throw SyncError("Wrong code. Ask the other device for a new code and try again.") }
        guard PairCrypto.verify(kc, role: "H", t, try b64(r, "proof")) else {
            throw SyncError("The other device could not prove it knows the code. Pairing cancelled.")
        }
        let ss = try sk.sharedSecretFromKeyAgreement(with: Curve25519.KeyAgreement.PublicKey(rawRepresentation: pkH))
        let hp = c.remoteHostPort
        store.savePeer(Peer(deviceId: idH, name: name, platform: h["platform"] as? String ?? "unknown",
                            secret: PairCrypto.pairSecret(shared: ss, kc: kc, t), lastHost: hp?.0, lastPort: hp?.1,
                            cursor: 0, lastSynced: nil))
        onEvent(.paired(name))
        Task.detached { [weak self] in await self?.syncAll() }
        return name
    }

    public func join(host: String, port: UInt16, code: String) async throws -> String {
        try await join(endpoint: .hostPort(host: NWEndpoint.Host(host), port: NWEndpoint.Port(rawValue: port)!), code: code)
    }

    public func unpair(_ id: String) { store.removePeer(id); onEvent(.statusChanged) }

    // MARK: sync

    @discardableResult
    /// `automatic`: a background pass, which skips devices that are backing off after failed attempts
    /// (30 s, 1, 2, 4 … up to 10 minutes) instead of knocking on an unreachable address every time.
    public func syncAll(automatic: Bool = false) async -> Int {
        let busy: Bool = q.sync { if syncing { return true }; syncing = true; return false }
        if busy { return 0 }
        defer { q.sync { syncing = false } }
        var ok = 0
        var err: String?
        let now = Date()
        for p in store.peers() {
            if automatic, let b = q.sync(execute: { backoff[p.deviceId] }), b.retryAt > now { err = "\(p.name): not reachable"; continue }
            do {
                try await syncPeer(p); ok += 1
                q.sync { backoff[p.deviceId] = nil }
            } catch {
                err = "\(p.name): \(error.localizedDescription)"
                q.sync {
                    let n = (backoff[p.deviceId]?.failures ?? 0) + 1
                    backoff[p.deviceId] = (n, Date().addingTimeInterval(min(600, 30 * pow(2, Double(min(n, 6) - 1)))))
                }
            }
        }
        q.sync { _online = ok > 0; _lastError = ok > 0 ? nil : err }
        onEvent(.statusChanged)
        return ok
    }

    private func endpoints(for p: Peer) -> [NWEndpoint] {
        var out: [NWEndpoint] = []
        if let d = q.sync(execute: { _discovered[p.deviceId] }) { out.append(d.endpoint) }
        if let h = p.lastHost, let port = p.lastPort, let nwPort = NWEndpoint.Port(rawValue: port) {
            out.append(.hostPort(host: NWEndpoint.Host(h), port: nwPort))
        }
        return out
    }

    private func syncPeer(_ p: Peer) async throws {
        let eps = endpoints(for: p)
        if eps.isEmpty { throw SyncError("not found on this network") }
        var last: Error = SyncError("unreachable")
        for ep in eps {
            let c = FramedConnection(NWConnection(to: ep, using: .tcp))
            do {
                try await c.start(timeout: 3)
                try await initiateSync(c, p)
                c.cancel()
                return
            } catch { last = error; c.cancel() }
        }
        throw last
    }

    private func initiateSync(_ c: FramedConnection, _ p: Peer) async throws {
        let nonceI = PairCrypto.randomBytes(16)
        try await c.sendJSON(["type": "hello", "device_id": deviceId, "nonce": nonceI.base64EncodedString(), "port": Int(port)])
        let h = try await c.recvJSON()
        if (h["type"] as? String) == "error" { throw SyncError("the other device no longer recognises this one — pair again") }
        guard (h["device_id"] as? String) == p.deviceId else { throw SyncError("unexpected device at that address") }
        let (kir, kri) = PairCrypto.sessionKeys(secret: p.secret, nonceI: nonceI, nonceR: try b64(h, "nonce"))
        var ch = SecureChannel(tx: kir, rx: kri)
        try await ch.send(c, ["type": "sync", "since": p.cursor])
        let theirs = try await ch.recv(c)
        guard (theirs["type"] as? String) == "changes" else { throw SyncError("protocol error") }
        let changed = applyRows(theirs["rows"])
        let since = (theirs["since"] as? NSNumber)?.int64Value ?? 0
        let mine = store.changes(since: since)
        try await ch.send(c, ["type": "changes", "rows": mine.rows.map(\.wire), "upto": mine.upto])
        let done = try await ch.recv(c)
        guard (done["type"] as? String) == "done" else { throw SyncError("protocol error") }
        if var peer = store.peer(p.deviceId) {
            peer.cursor = max(peer.cursor, (theirs["upto"] as? NSNumber)?.int64Value ?? 0)
            peer.lastSynced = DateUtil.nowMs()
            if let hp = c.remoteHostPort { peer.lastHost = hp.0; peer.lastPort = hp.1 }
            store.savePeer(peer)
        }
        if changed { onEvent(.dataChanged) }
    }

    private func respondSync(_ c: FramedConnection, _ hello: [String: Any]) async throws {
        let id = hello["device_id"] as? String ?? ""
        guard let p = store.peer(id) else {
            try await c.sendJSON(["type": "error", "message": "unknown_peer"])
            return
        }
        let nonceI = try b64(hello, "nonce")
        let nonceR = PairCrypto.randomBytes(16)
        try await c.sendJSON(["type": "hello", "device_id": deviceId, "nonce": nonceR.base64EncodedString(), "port": Int(port)])
        let (kir, kri) = PairCrypto.sessionKeys(secret: p.secret, nonceI: nonceI, nonceR: nonceR)
        var ch = SecureChannel(tx: kri, rx: kir)
        let req = try await ch.recv(c)
        guard (req["type"] as? String) == "sync" else { throw SyncError("protocol error") }
        let mine = store.changes(since: (req["since"] as? NSNumber)?.int64Value ?? 0)
        try await ch.send(c, ["type": "changes", "since": p.cursor, "rows": mine.rows.map(\.wire), "upto": mine.upto])
        let theirs = try await ch.recv(c)
        guard (theirs["type"] as? String) == "changes" else { throw SyncError("protocol error") }
        let changed = applyRows(theirs["rows"])
        try await ch.send(c, ["type": "done"])
        if var peer = store.peer(id) {
            peer.cursor = max(peer.cursor, (theirs["upto"] as? NSNumber)?.int64Value ?? 0)
            peer.lastSynced = DateUtil.nowMs()
            if let hp = c.remoteHostPort { peer.lastHost = hp.0 }
            if let pn = (hello["port"] as? NSNumber)?.intValue, pn > 0, pn < 65536 { peer.lastPort = UInt16(pn) }
            store.savePeer(peer)
        }
        q.sync { _online = true }
        if changed { onEvent(.dataChanged) }
        onEvent(.statusChanged)
    }

    private func applyRows(_ rows: Any?) -> Bool {
        let records = ((rows as? [[String: Any]]) ?? []).compactMap(Record.init(wire:)).filter { Tables.all.contains($0.table) }
        return store.applyAll(records)
    }
}
