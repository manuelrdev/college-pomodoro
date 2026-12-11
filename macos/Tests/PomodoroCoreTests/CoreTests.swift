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
}
