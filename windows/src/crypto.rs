//! Pairing and session cryptography (docs/PROTOCOL.md §3–4).
use chacha20poly1305::aead::{Aead, KeyInit};
use chacha20poly1305::{ChaCha20Poly1305, Key, Nonce};
use hkdf::Hkdf;
use hmac::{Hmac, Mac};
use rand::Rng;
use sha2::{Digest, Sha256};

pub const CODE_ALPHABET: &[u8] = b"23456789ABCDEFGHJKMNPQRSTUVWXYZ";
pub const PBKDF2_ITERATIONS: u32 = 200_000;
const LABEL: &[u8] = b"cpomo-pair-v1";

pub fn generate_code() -> String {
    let mut rng = rand::rngs::OsRng;
    let c: String = (0..8).map(|_| CODE_ALPHABET[rng.gen_range(0..CODE_ALPHABET.len())] as char).collect();
    format!("{}-{}", &c[..4], &c[4..])
}

pub fn normalize_code(code: &str) -> String {
    code.chars().filter(|c| !c.is_whitespace() && *c != '-').collect::<String>().to_uppercase()
}

pub fn random_bytes<const N: usize>() -> [u8; N] {
    let mut b = [0u8; N];
    rand::rngs::OsRng.fill(&mut b[..]);
    b
}

pub fn code_key(code: &str, nonce_j: &[u8], nonce_h: &[u8]) -> [u8; 32] {
    let mut salt = LABEL.to_vec();
    salt.extend_from_slice(nonce_j);
    salt.extend_from_slice(nonce_h);
    let mut out = [0u8; 32];
    pbkdf2::pbkdf2_hmac::<Sha256>(normalize_code(code).as_bytes(), &salt, PBKDF2_ITERATIONS, &mut out);
    out
}

pub fn transcript(pk_j: &[u8], pk_h: &[u8], nonce_j: &[u8], nonce_h: &[u8], id_j: &str, id_h: &str) -> [u8; 32] {
    let mut h = Sha256::new();
    h.update(LABEL);
    h.update(pk_j);
    h.update(pk_h);
    h.update(nonce_j);
    h.update(nonce_h);
    h.update(id_j.as_bytes());
    h.update([0u8]);
    h.update(id_h.as_bytes());
    h.finalize().into()
}

pub fn proof(kc: &[u8; 32], role: u8, t: &[u8; 32]) -> [u8; 32] {
    let mut m = <Hmac<Sha256> as Mac>::new_from_slice(kc).unwrap();
    m.update(&[role]);
    m.update(t);
    m.finalize().into_bytes().into()
}

pub fn verify_proof(kc: &[u8; 32], role: u8, t: &[u8; 32], got: &[u8]) -> bool {
    let mut m = <Hmac<Sha256> as Mac>::new_from_slice(kc).unwrap();
    m.update(&[role]);
    m.update(t);
    m.verify_slice(got).is_ok()
}

pub fn pair_secret(shared: &[u8], kc: &[u8; 32], t: &[u8; 32]) -> [u8; 32] {
    let hk = Hkdf::<Sha256>::new(Some(kc), shared);
    let mut info = b"cpomo-pair-secret-v1".to_vec();
    info.extend_from_slice(t);
    let mut out = [0u8; 32];
    hk.expand(&info, &mut out).unwrap();
    out
}

/// (initiator→responder key, responder→initiator key)
pub fn session_keys(secret: &[u8; 32], nonce_i: &[u8], nonce_r: &[u8]) -> ([u8; 32], [u8; 32]) {
    let mut salt = nonce_i.to_vec();
    salt.extend_from_slice(nonce_r);
    let hk = Hkdf::<Sha256>::new(Some(&salt), secret);
    let mut okm = [0u8; 64];
    hk.expand(b"cpomo-session-v1", &mut okm).unwrap();
    let mut a = [0u8; 32];
    let mut b = [0u8; 32];
    a.copy_from_slice(&okm[..32]);
    b.copy_from_slice(&okm[32..]);
    (a, b)
}

pub fn counter_nonce(counter: u64) -> [u8; 12] {
    let mut n = [0u8; 12];
    n[4..].copy_from_slice(&counter.to_be_bytes());
    n
}

pub fn seal(key: &[u8; 32], counter: u64, plain: &[u8]) -> Vec<u8> {
    let c = ChaCha20Poly1305::new(Key::from_slice(key));
    c.encrypt(Nonce::from_slice(&counter_nonce(counter)), plain).expect("encrypt")
}

pub fn open(key: &[u8; 32], counter: u64, sealed: &[u8]) -> Option<Vec<u8>> {
    let c = ChaCha20Poly1305::new(Key::from_slice(key));
    c.decrypt(Nonce::from_slice(&counter_nonce(counter)), sealed).ok()
}

#[cfg(test)]
mod tests {
    use super::*;
    use x25519_dalek::{PublicKey, StaticSecret};

    /// Checks shared/test-vectors.json so the Swift app is held to the same bytes.
    #[test]
    fn shared_test_vectors() {
        let v: serde_json::Value =
            serde_json::from_str(include_str!("../../shared/test-vectors.json")).unwrap();
        let h = |k: &str| hex::decode(v[k].as_str().unwrap()).unwrap();
        let sk_j: [u8; 32] = h("secret_j").try_into().unwrap();
        let sk_h: [u8; 32] = h("secret_h").try_into().unwrap();
        let pk_j = PublicKey::from(&StaticSecret::from(sk_j));
        let pk_h = PublicKey::from(&StaticSecret::from(sk_h));
        assert_eq!(hex::encode(pk_j.as_bytes()), v["public_j"]);
        assert_eq!(hex::encode(pk_h.as_bytes()), v["public_h"]);
        let (nj, nh) = (h("nonce_j"), h("nonce_h"));
        let code = v["code"].as_str().unwrap();
        let kc = code_key(code, &nj, &nh);
        assert_eq!(hex::encode(kc), v["code_key"]);
        let t = transcript(pk_j.as_bytes(), pk_h.as_bytes(), &nj, &nh, v["id_j"].as_str().unwrap(), v["id_h"].as_str().unwrap());
        assert_eq!(hex::encode(t), v["transcript"]);
        assert_eq!(hex::encode(proof(&kc, b'J', &t)), v["proof_j"]);
        assert_eq!(hex::encode(proof(&kc, b'H', &t)), v["proof_h"]);
        let ss = StaticSecret::from(sk_j).diffie_hellman(&pk_h);
        let ss2 = StaticSecret::from(sk_h).diffie_hellman(&pk_j);
        assert_eq!(ss.as_bytes(), ss2.as_bytes());
        let s = pair_secret(ss.as_bytes(), &kc, &t);
        assert_eq!(hex::encode(s), v["pair_secret"]);
        let (ki, kr) = session_keys(&s, &h("session_nonce_i"), &h("session_nonce_r"));
        assert_eq!(hex::encode(ki), v["key_i_to_r"]);
        assert_eq!(hex::encode(kr), v["key_r_to_i"]);
        let sealed = seal(&ki, 7, v["plaintext"].as_str().unwrap().as_bytes());
        assert_eq!(hex::encode(&sealed), v["sealed_counter_7"]);
        assert_eq!(open(&ki, 7, &sealed).unwrap(), v["plaintext"].as_str().unwrap().as_bytes());
    }
}
