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
