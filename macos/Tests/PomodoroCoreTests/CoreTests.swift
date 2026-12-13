import ImageIO
import CryptoKit
import XCTest
@testable import PomodoroCore

final class CoreTests: XCTestCase {
    /// Same bytes as the Rust app (shared/test-vectors.json).
    func testSharedVectors() throws {
        let v = try JSONSerialization.jsonObject(with: Data(SharedData.testVectors.utf8)) as! [String: String]
        let h = { (k: String) in Data(hex: v[k]!) }
        let skJ = try Curve25519.KeyAgreement.PrivateKey(rawRepresentation: h("secret_j"))
        let skH = try Curve25519.KeyAgreement.PrivateKey(rawRepresentation: h("secret_h"))
        XCTAssertEqual(skJ.publicKey.rawRepresentation.hex, v["public_j"])
        XCTAssertEqual(skH.publicKey.rawRepresentation.hex, v["public_h"])
        let kc = PairCrypto.codeKey(v["code"]!, nonceJ: h("nonce_j"), nonceH: h("nonce_h"))
        XCTAssertEqual(kc.hex, v["code_key"])
        let t = PairCrypto.transcript(pkJ: h("public_j"), pkH: h("public_h"), nonceJ: h("nonce_j"), nonceH: h("nonce_h"), idJ: v["id_j"]!, idH: v["id_h"]!)
        XCTAssertEqual(t.hex, v["transcript"])
        XCTAssertEqual(PairCrypto.proof(kc, role: "J", t).hex, v["proof_j"])
        XCTAssertEqual(PairCrypto.proof(kc, role: "H", t).hex, v["proof_h"])
        XCTAssertTrue(PairCrypto.verify(kc, role: "H", t, h("proof_h")))
        let ss = try skJ.sharedSecretFromKeyAgreement(with: skH.publicKey)
        let s = PairCrypto.pairSecret(shared: ss, kc: kc, t)
        XCTAssertEqual(s.hex, v["pair_secret"])
        let (ki, kr) = PairCrypto.sessionKeys(secret: s, nonceI: h("session_nonce_i"), nonceR: h("session_nonce_r"))
        XCTAssertEqual(ki.hex, v["key_i_to_r"])
        XCTAssertEqual(kr.hex, v["key_r_to_i"])
        let sealed = PairCrypto.seal(key: ki, counter: 7, Data(v["plaintext"]!.utf8))
        XCTAssertEqual(sealed.hex, v["sealed_counter_7"])
        XCTAssertEqual(PairCrypto.open(key: ki, counter: 7, sealed), Data(v["plaintext"]!.utf8))
    }

    func testSyllabusImportOnce() throws {
        let example = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../../shared/syllabus-example.json")
        let text = "Here you go:\n```json\n" + (try String(contentsOf: example, encoding: .utf8)) + "\n```"
        let store = try Store(url: FileManager.default.temporaryDirectory.appendingPathComponent("syl-\(UUID()).sqlite3"))
        let v = try SyllabusImport.parse(text)
        let a = SyllabusImport.apply(v, to: store)
        XCTAssertEqual([a.coursesCreated, a.coursesMatched, a.tasksAdded, a.duplicates, a.undated, a.updated], [2, 0, 7, 0, 1, 0])
        XCTAssertEqual(a.semester, "Spring 2027")
        let b = SyllabusImport.apply(v, to: store)
        XCTAssertEqual([b.tasksAdded, b.duplicates, b.coursesMatched, b.updated], [0, 7, 2, 0])
        // An improved file adds the new subtask to the existing week instead of duplicating it.
        var v2 = v
        var courses = v2["courses"] as! [[String: Any]]
        var items = courses[0]["items"] as! [[String: Any]]
        var subs = items[0]["subtasks"] as! [Any]
        subs.append(["title": "Linear & quadratic inequalities", "due": "2026-12-11"])
        items[0]["subtasks"] = subs; courses[0]["items"] = items; v2["courses"] = courses
        let c = SyllabusImport.apply(v2, to: store)
        XCTAssertEqual([c.tasksAdded, c.updated, c.duplicates], [0, 1, 6])
        let week = store.all(StudyTask.self).first { $0.title.hasPrefix("Week 1") }!
        XCTAssertEqual(week.type, .weekStudy); XCTAssertEqual(week.startDate, "2026-12-08"); XCTAssertEqual(week.subtasks.count, 5)
        XCTAssertEqual(week.subtasks[0].due, "2026-12-08")
        XCTAssertTrue(week.isMultiDay)
        let mid = store.all(StudyTask.self).first { $0.title == "Midterm 1" }!
        XCTAssertEqual(mid.type, .test); XCTAssertEqual(mid.priority, .high); XCTAssertEqual(mid.dueDate, "2027-02-25")
        XCTAssertTrue(mid.notes.hasPrefix("At 18:30."))
        XCTAssertTrue(store.all(StudyTask.self).contains { $0.title == "Group project" && $0.isSomeday })
        XCTAssertThrowsError(try SyllabusImport.parse("{\"hello\": 1}"))
    }

    func testLWW() throws {
        let dir = FileManager.default.temporaryDirectory
        let a = try Store(url: dir.appendingPathComponent("a-\(UUID()).sqlite3"))
        let b = try Store(url: dir.appendingPathComponent("b-\(UUID()).sqlite3"))
        a.save(StudyTask(title: "A"))
        let rows = a.changes(since: 0).rows
        XCTAssertTrue(b.apply(rows[0]))
        XCTAssertFalse(b.apply(rows[0]))
        Thread.sleep(forTimeInterval: 0.005)
        var t = b.all(StudyTask.self)[0]; t.title = "B"; b.save(t)
        XCTAssertTrue(a.apply(b.changes(since: 0).rows.last!))
        XCTAssertEqual(a.all(StudyTask.self)[0].title, "B")
        XCTAssertFalse(b.apply(rows[0]))
    }

    func testSettingsDefaultsAndTheme() {
        let s = Settings.standard
        XCTAssertEqual(s.pomodoroMinutes, 25)
        XCTAssertTrue(s.listVisible("tomorrow"))
        let scheme = M3.scheme(seed: RGB(hex: "#5B9EA0")!, dark: true)
        // Must match the Rust app's theme test output.
        print("dark primary", scheme.primary.hex, "bg", scheme.background.hex)
        print("light primary", M3.scheme(seed: RGB(hex: "#5B9EA0")!, dark: false).primary.hex)
    }

    /// Every scene renders; with CPOMO_SCENE_DIR set, also writes PNG previews there.
    func testAllScenesRender() throws {
        let dir = ProcessInfo.processInfo.environment["CPOMO_SCENE_DIR"]
        for s in SceneLibrary.scenes {
            let img = try XCTUnwrap(SceneLibrary.render(s, width: 800, height: 450))
            XCTAssertEqual(img.width, 800)
            if let dir {
                let url = URL(fileURLWithPath: dir).appendingPathComponent(s.id + ".png") as CFURL
                let dest = CGImageDestinationCreateWithURL(url, "public.png" as CFString, 1, nil)!
                CGImageDestinationAddImage(dest, img, nil); CGImageDestinationFinalize(dest)
            }
            // A frame 5 s into the animation: still picture with the moving layer on top.
            let still = try XCTUnwrap(SceneLibrary.renderBack(s, width: 800, height: 450))
            let mv = try XCTUnwrap(SceneLibrary.renderFront(s, SceneLibrary.Anim(t: 5, tp: 5, k: 1), width: 800, height: 450))
            let ctx = CGContext(data: nil, width: 800, height: 450, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.interpolationQuality = .none
            ctx.draw(still, in: CGRect(x: 0, y: 0, width: 800, height: 450))
            ctx.draw(mv, in: CGRect(x: 0, y: 0, width: 800, height: 450))
            if let dir {
                let url = URL(fileURLWithPath: dir).appendingPathComponent(s.id + "-t5.png") as CFURL
                let dest = CGImageDestinationCreateWithURL(url, "public.png" as CFString, 1, nil)!
                CGImageDestinationAddImage(dest, ctx.makeImage()!, nil); CGImageDestinationFinalize(dest)
            }
        }
    }

    /// Frame cost of the animated layer at Retina full-window size (prints only; run with CPOMO_BENCH=1).
    /// CPU time and wall time per front-layer frame at 3024x1718 (CPOMO_BENCH=1; CPOMO_STRIPS=n).
    func testFrameCPU() throws {
        guard ProcessInfo.processInfo.environment["CPOMO_BENCH"] != nil else { return }
        let strips = Int(ProcessInfo.processInfo.environment["CPOMO_STRIPS"] ?? "") ?? 0
        _ = strips
        func cpu() -> Double { var r = rusage(); getrusage(RUSAGE_SELF, &r)
            return Double(r.ru_utime.tv_sec + r.ru_stime.tv_sec) + Double(r.ru_utime.tv_usec + r.ru_stime.tv_usec) / 1e6 }
        let surf = try XCTUnwrap(SceneLibrary.makeSurface(width: 3024, height: 1718))
        var tc = 0.0, tw = 0.0, n = 0
        for round in 0..<3 {
            for id in ["misty_lake", "aurora_borealis", "midnight_tokyo", "under_ocean"] {
                let s = try XCTUnwrap(SceneLibrary.scene(id))
                let c0 = cpu(), t0 = Date()
                for f in 0..<40 { let a = SceneLibrary.Anim(t: 3 + Double(f) / 60, tp: 3 + Double(f) / 60, k: 1); SceneLibrary.renderFront(s, a, into: surf, strips: strips) }
                if round > 0 { tc += cpu() - c0; tw += Date().timeIntervalSince(t0); n += 40 }
            }
        }
        print(String(format: "BENCHCPU cpu %.1f ms/frame, wall %.1f ms/frame", tc * 1000 / Double(n), tw * 1000 / Double(n)))
    }

    func testFrameCost() throws {
        guard ProcessInfo.processInfo.environment["CPOMO_BENCH"] != nil else { return }
        for id in ["misty_lake", "morning_pines", "aurora_borealis", "rainy_window", "midnight_tokyo", "under_ocean", "coral_reef_night", "pcb_midnight"] {
            let s = try XCTUnwrap(SceneLibrary.scene(id))
            let t0 = Date()
            _ = SceneLibrary.renderBack(s, width: 2880, height: 1800)
            let back = Date().timeIntervalSince(t0)
            let t1 = Date()
            for f in 0..<10 { _ = SceneLibrary.renderFront(s, SceneLibrary.Anim(t: 3 + Double(f) / 60, tp: 3, k: 1), width: 2880, height: 1800) }
            print(String(format: "BENCH %@: back %.1f ms, front %.1f ms/frame", id, back * 1000, Date().timeIntervalSince(t1) * 100))
        }
    }

    /// Two devices sharing one folder converge. With CPOMO_CLOUD_DIR set, the folder is kept there
    /// so the Windows test can read the Mac snapshot (interop check).
    func testCloudFolderSync() throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("cpomo-cloud-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        let a = try Store(url: tmp.appendingPathComponent("a.sqlite3")), b = try Store(url: tmp.appendingPathComponent("b.sqlite3"))
        a.put("courses", "c1", ["name": "Calculus", "color_hex": "#112233"])
        let root = ProcessInfo.processInfo.environment["CPOMO_CLOUD_DIR"].map { URL(fileURLWithPath: $0) } ?? tmp.appendingPathComponent("cloud")
        let ca = CloudSync(store: a, platform: "macos", deviceName: { "Mac A" })
        let cb = CloudSync(store: b, platform: "macos", deviceName: { "Mac B" })
        try FileManager.default.createDirectory(at: root.appendingPathComponent("College Pomodoro Sync/devices"), withIntermediateDirectories: true)
        for s in [a, b] { s.setMeta("cloud_provider", "folder"); s.setMeta("cloud_root", root.path) }
        ca.cycle(force: false); cb.cycle(force: false)
        XCTAssertEqual(b.get("courses", "c1")?.data["name"] as? String, "Calculus")
        b.put("courses", "c1", ["name": "Calculus II", "color_hex": "#112233"])
        cb.cycle(force: false); ca.cycle(force: false)
        XCTAssertEqual(a.get("courses", "c1")?.data["name"] as? String, "Calculus II")
        XCTAssertEqual(ca.devices.count, 2)
    }
}
