// Pairing and session cryptography (docs/PROTOCOL.md §3–4), CryptoKit + CommonCrypto.
import CommonCrypto
import CryptoKit
import Foundation

public enum PairCrypto {
    public static let alphabet = Array("23456789ABCDEFGHJKMNPQRSTUVWXYZ")
    public static let pbkdf2Iterations: UInt32 = 200_000
    static let label = Data("cpomo-pair-v1".utf8)

    public static func generateCode() -> String {
        var rng = SystemRandomNumberGenerator()
        let c = String((0..<8).map { _ in alphabet[Int(rng.next(upperBound: UInt32(alphabet.count)))] })
        return "\(c.prefix(4))-\(c.suffix(4))"
    }

    public static func normalize(_ code: String) -> String {
        code.filter { !$0.isWhitespace && $0 != "-" }.uppercased()
    }

    public static func randomBytes(_ n: Int) -> Data {
        var d = Data(count: n)
        _ = d.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, n, $0.baseAddress!) }
        return d
    }

    public static func codeKey(_ code: String, nonceJ: Data, nonceH: Data) -> Data {
        let password = Array(normalize(code).utf8)
        let salt = Array(label + nonceJ + nonceH)
        var out = [UInt8](repeating: 0, count: 32)
        let rc = password.withUnsafeBufferPointer { pw in
            CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), pw.baseAddress.map { UnsafeRawPointer($0).assumingMemoryBound(to: CChar.self) },
                                 pw.count, salt, salt.count, CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                                 pbkdf2Iterations, &out, out.count)
        }
        precondition(rc == kCCSuccess, "PBKDF2 failed")
        return Data(out)
    }

    public static func transcript(pkJ: Data, pkH: Data, nonceJ: Data, nonceH: Data, idJ: String, idH: String) -> Data {
        var h = SHA256()
        h.update(data: label); h.update(data: pkJ); h.update(data: pkH)
        h.update(data: nonceJ); h.update(data: nonceH)
        h.update(data: Data(idJ.utf8)); h.update(data: Data([0])); h.update(data: Data(idH.utf8))
        return Data(h.finalize())
    }

    public static func proof(_ kc: Data, role: Character, _ t: Data) -> Data {
        var m = Data([role.asciiValue!]); m.append(t)
        return Data(HMAC<SHA256>.authenticationCode(for: m, using: SymmetricKey(data: kc)))
    }

    public static func verify(_ kc: Data, role: Character, _ t: Data, _ got: Data) -> Bool {
        var m = Data([role.asciiValue!]); m.append(t)
        return HMAC<SHA256>.isValidAuthenticationCode(got, authenticating: m, using: SymmetricKey(data: kc))
    }

    public static func pairSecret(shared: SharedSecret, kc: Data, _ t: Data) -> Data {
        var info = Data("cpomo-pair-secret-v1".utf8); info.append(t)
        let k = shared.hkdfDerivedSymmetricKey(using: SHA256.self, salt: kc, sharedInfo: info, outputByteCount: 32)
        return k.withUnsafeBytes { Data($0) }
    }

    /// (initiator→responder, responder→initiator)
    public static func sessionKeys(secret: Data, nonceI: Data, nonceR: Data) -> (Data, Data) {
        let okm = HKDF<SHA256>.deriveKey(inputKeyMaterial: SymmetricKey(data: secret), salt: nonceI + nonceR,
                                         info: Data("cpomo-session-v1".utf8), outputByteCount: 64)
        let d = okm.withUnsafeBytes { Data($0) }
        return (d.prefix(32), d.suffix(32))
    }

    static func nonce(_ counter: UInt64) -> ChaChaPoly.Nonce {
        var n = Data(count: 4)
        withUnsafeBytes(of: counter.bigEndian) { n.append(contentsOf: $0) }
        return try! ChaChaPoly.Nonce(data: n)
    }

    public static func seal(key: Data, counter: UInt64, _ plain: Data) -> Data {
        let box = try! ChaChaPoly.seal(plain, using: SymmetricKey(data: key), nonce: nonce(counter))
        return box.ciphertext + box.tag
    }

    public static func open(key: Data, counter: UInt64, _ sealed: Data) -> Data? {
        guard sealed.count >= 16 else { return nil }
        let s = Data(sealed)
        guard let box = try? ChaChaPoly.SealedBox(nonce: nonce(counter), ciphertext: s.prefix(s.count - 16), tag: s.suffix(16)) else { return nil }
        return try? ChaChaPoly.open(box, using: SymmetricKey(data: key))
    }
}
