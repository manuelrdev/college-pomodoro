//! Wi‑Fi pairing + encrypted delta sync between this app and the macOS app.
//! Wire format: docs/PROTOCOL.md. Blocking sockets on worker threads.
use crate::crypto;
use crate::model::Record;
use crate::store::{now_ms, Peer, Store};
use base64::engine::general_purpose::STANDARD as B64;
use base64::Engine;
use serde_json::{json, Value};
use std::collections::HashMap;
use std::io::{self, Read, Write};
use std::net::{IpAddr, SocketAddr, TcpListener, TcpStream, ToSocketAddrs};
use std::sync::atomic::{AtomicBool, AtomicI64, Ordering};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};
use x25519_dalek::{PublicKey, StaticSecret};

pub const DEFAULT_PORT: u16 = 47821;
pub const SERVICE_TYPE: &str = "_cpomo._tcp.local.";
const MAX_FRAME: usize = 16 * 1024 * 1024;
pub const PLATFORM: &str = if cfg!(windows) { "windows" } else if cfg!(target_os = "macos") { "macos" } else { "linux" };

#[derive(Clone, Debug)]
pub enum SyncEvent {
    DataChanged,
    StatusChanged,
    Paired(String),
    PairingFailed(String),
}

#[derive(Clone, Debug)]
pub struct Discovered {
    pub device_id: String,
    pub name: String,
    pub addrs: Vec<IpAddr>,
    pub port: u16,
}

struct PairWindow {
    code: String,
    expires: Instant,
}

pub struct SyncService {
    pub store: Arc<Mutex<Store>>,
    device_name: Mutex<String>,
    port: Mutex<u16>,
    pairing: Mutex<Option<PairWindow>>,
    discovered: Mutex<HashMap<String, Discovered>>,
    online: AtomicBool,
    last_error: Mutex<Option<String>>,
    dirty_at: AtomicI64,
    syncing: Mutex<()>,
    /// Paired devices that could not be reached: consecutive failures and when to try again on our own.
    backoff: Mutex<HashMap<String, (u32, Instant)>>,
    /// Incoming connections being served (capped, so a flood cannot start unlimited threads).
    incoming: Arc<std::sync::atomic::AtomicUsize>,
    on_event: Box<dyn Fn(SyncEvent) + Send + Sync>,
    mdns: Mutex<Option<mdns_sd::ServiceDaemon>>,
}

// ---------------- framing ----------------
pub fn write_frame(s: &mut TcpStream, payload: &[u8]) -> io::Result<()> {
    let mut buf = (payload.len() as u32).to_be_bytes().to_vec();
    buf.extend_from_slice(payload);
    s.write_all(&buf)
}

pub fn read_frame(s: &mut TcpStream) -> io::Result<Vec<u8>> {
    let mut len = [0u8; 4];
    s.read_exact(&mut len)?;
    let n = u32::from_be_bytes(len) as usize;
    if n > MAX_FRAME {
        return Err(io::Error::new(io::ErrorKind::InvalidData, "frame too large"));
    }
    let mut buf = vec![0u8; n];
    s.read_exact(&mut buf)?;
    Ok(buf)
}

fn send_json(s: &mut TcpStream, v: &Value) -> io::Result<()> {
    write_frame(s, v.to_string().as_bytes())
}

fn recv_json(s: &mut TcpStream) -> io::Result<Value> {
    let b = read_frame(s)?;
    serde_json::from_slice(&b).map_err(|e| io::Error::new(io::ErrorKind::InvalidData, e))
}

fn bad(msg: &str) -> io::Error {
    io::Error::new(io::ErrorKind::InvalidData, msg.to_string())
}

fn b64(v: &Value, k: &str) -> io::Result<Vec<u8>> {
    B64.decode(v[k].as_str().ok_or_else(|| bad(k))?).map_err(|_| bad(k))
}

struct Channel {
    tx: [u8; 32],
    rx: [u8; 32],
    tx_n: u64,
    rx_n: u64,
}
impl Channel {
    fn send(&mut self, s: &mut TcpStream, v: &Value) -> io::Result<()> {
        let sealed = crypto::seal(&self.tx, self.tx_n, v.to_string().as_bytes());
        self.tx_n += 1;
        write_frame(s, &sealed)
    }
    fn recv(&mut self, s: &mut TcpStream) -> io::Result<Value> {
        let sealed = read_frame(s)?;
        let plain = crypto::open(&self.rx, self.rx_n, &sealed).ok_or_else(|| bad("decrypt failed"))?;
        self.rx_n += 1;
        serde_json::from_slice(&plain).map_err(|e| io::Error::new(io::ErrorKind::InvalidData, e))
    }
}

fn parse_rows(v: &Value) -> Vec<Record> {
    v["rows"]
        .as_array()
        .map(|a| a.iter().filter_map(|r| serde_json::from_value(r.clone()).ok()).collect())
        .unwrap_or_default()
}

pub fn local_ipv4s() -> Vec<IpAddr> {
    if_addrs::get_if_addrs()
        .map(|v| {
            v.into_iter()
                .filter(|i| !i.is_loopback() && i.ip().is_ipv4())
                .map(|i| i.ip())
                .collect()
        })
        .unwrap_or_default()
}

impl SyncService {
    pub fn new(store: Arc<Mutex<Store>>, on_event: impl Fn(SyncEvent) + Send + Sync + 'static) -> Arc<Self> {
        let name = {
            let s = store.lock().unwrap();
            s.meta("device_name").unwrap_or_else(default_device_name)
        };
        Arc::new(SyncService {
            store,
            device_name: Mutex::new(name),
            port: Mutex::new(0),
            pairing: Mutex::new(None),
            discovered: Mutex::new(HashMap::new()),
            online: AtomicBool::new(false),
            last_error: Mutex::new(None),
            dirty_at: AtomicI64::new(0),
            syncing: Mutex::new(()),
            backoff: Mutex::new(HashMap::new()),
            incoming: Arc::new(std::sync::atomic::AtomicUsize::new(0)),
            on_event: Box::new(on_event),
            mdns: Mutex::new(None),
        })
    }

    pub fn device_id(&self) -> String {
        self.store.lock().unwrap().device_id.clone()
    }
    pub fn device_name(&self) -> String {
        self.device_name.lock().unwrap().clone()
    }
    pub fn port(&self) -> u16 {
        *self.port.lock().unwrap()
    }
    pub fn is_online(&self) -> bool {
        self.online.load(Ordering::Relaxed)
    }
    pub fn last_error(&self) -> Option<String> {
        self.last_error.lock().unwrap().clone()
    }
    pub fn peers(&self) -> Vec<Peer> {
        self.store.lock().unwrap().peers()
    }
    pub fn discovered(&self) -> Vec<Discovered> {
        let me = self.device_id();
        let mut v: Vec<_> = self.discovered.lock().unwrap().values().filter(|d| d.device_id != me).cloned().collect();
        v.sort_by(|a, b| a.name.cmp(&b.name));
        v
    }
    pub fn last_synced(&self) -> Option<i64> {
        self.peers().iter().filter_map(|p| p.last_synced).max()
    }

    /// Bind the listener, advertise over mDNS, browse, and run the periodic sync loop.
    pub fn start(self: &Arc<Self>) {
        let listener = TcpListener::bind(("0.0.0.0", DEFAULT_PORT)).or_else(|_| TcpListener::bind(("0.0.0.0", 0)));
        match listener {
            Ok(l) => {
                *self.port.lock().unwrap() = l.local_addr().map(|a| a.port()).unwrap_or(0);
                let me = self.clone();
                std::thread::spawn(move || {
                    for stream in l.incoming().flatten() {
                        let busy = me.incoming.clone();
                        if busy.fetch_add(1, Ordering::SeqCst) >= 8 {
                            busy.fetch_sub(1, Ordering::SeqCst);
                            continue; // dropped: the other side retries later
                        }
                        let me = me.clone();
                        std::thread::spawn(move || {
                            if let Err(e) = me.handle_incoming(stream) {
                                eprintln!("incoming connection: {e}");
                            }
                            busy.fetch_sub(1, Ordering::SeqCst);
                        });
                    }
                });
            }
            Err(e) => *self.last_error.lock().unwrap() = Some(format!("Cannot listen for sync: {e}")),
        }
        self.start_mdns();
        let me = self.clone();
        std::thread::spawn(move || {
            std::thread::sleep(Duration::from_secs(2));
            me.sync_pass(true);
            let mut last_full = Instant::now();
            loop {
                std::thread::sleep(Duration::from_millis(500));
                let dirty = me.dirty_at.load(Ordering::Relaxed);
                if dirty > 0 && now_ms() - dirty > 2000 {
                    me.dirty_at.store(0, Ordering::Relaxed);
                    me.sync_pass(true);
                    last_full = Instant::now();
                } else if last_full.elapsed() > Duration::from_secs(30) {
                    me.sync_pass(true);
                    last_full = Instant::now();
                }
            }
        });
    }

    fn start_mdns(self: &Arc<Self>) {
        let Ok(daemon) = mdns_sd::ServiceDaemon::new() else { return };
        let id = self.device_id();
        let host = format!("cpomo-{}.local.", &id[..8]);
        let props = [("id", id.as_str()), ("v", "1")];
        let ips = local_ipv4s();
        if let Ok(info) = mdns_sd::ServiceInfo::new(SERVICE_TYPE, &self.device_name(), &host, &ips[..], self.port(), &props[..]) {
            let _ = daemon.register(info.enable_addr_auto());
        }
        if let Ok(rx) = daemon.browse(SERVICE_TYPE) {
            let me = self.clone();
            std::thread::spawn(move || {
                let mut by_fullname: HashMap<String, String> = HashMap::new();
                while let Ok(ev) = rx.recv() {
                    match ev {
                        mdns_sd::ServiceEvent::ServiceResolved(info) => {
                            let Some(id) = info.get_property_val_str("id").map(|s| s.to_string()) else { continue };
                            let name = info.get_fullname().split("._cpomo").next().unwrap_or("").replace("\\032", " ");
                            let addrs: Vec<IpAddr> = info.get_addresses().iter().copied().collect();
                            by_fullname.insert(info.get_fullname().to_string(), id.clone());
                            // A device that shows up on this network again is worth trying right away.
                            me.backoff.lock().unwrap().remove(&id);
                            me.discovered.lock().unwrap().insert(
                                id.clone(),
                                Discovered { device_id: id, name, addrs, port: info.get_port() },
                            );
                            (me.on_event)(SyncEvent::StatusChanged);
                        }
                        mdns_sd::ServiceEvent::ServiceRemoved(_, full) => {
                            if let Some(id) = by_fullname.remove(&full) {
                                me.discovered.lock().unwrap().remove(&id);
                                (me.on_event)(SyncEvent::StatusChanged);
                            }
                        }
                        _ => {}
                    }
                }
            });
        }
        *self.mdns.lock().unwrap() = Some(daemon);
    }

    pub fn mark_dirty(&self) {
        if self.dirty_at.load(Ordering::Relaxed) == 0 {
            self.dirty_at.store(now_ms(), Ordering::Relaxed);
        }
    }

    // ---------------- pairing (host side) ----------------
    pub fn open_pairing(&self) -> String {
        let code = crypto::generate_code();
        *self.pairing.lock().unwrap() = Some(PairWindow { code: code.clone(), expires: Instant::now() + Duration::from_secs(180) });
        code
    }
    pub fn close_pairing(&self) {
        *self.pairing.lock().unwrap() = None;
    }
    pub fn pairing_code(&self) -> Option<(String, u64)> {
        let g = self.pairing.lock().unwrap();
        g.as_ref().and_then(|w| {
            let left = w.expires.saturating_duration_since(Instant::now()).as_secs();
            (left > 0).then(|| (w.code.clone(), left))
        })
    }

    fn handle_incoming(self: &Arc<Self>, mut s: TcpStream) -> io::Result<()> {
        s.set_read_timeout(Some(Duration::from_secs(30)))?;
        // A peer that stops reading must not hold this thread forever.
        s.set_write_timeout(Some(Duration::from_secs(30)))?;
        s.set_nodelay(true).ok();
        let first = recv_json(&mut s)?;
        match first["type"].as_str() {
            Some("pair_hello") => self.host_pairing(s, first),
            Some("hello") => self.respond_sync(s, first),
            _ => Err(bad("unknown message")),
        }
    }

    fn host_pairing(self: &Arc<Self>, mut s: TcpStream, hello: Value) -> io::Result<()> {
        let code = match self.pairing_code() {
            Some((c, _)) => c,
            None => {
                send_json(&mut s, &json!({"type":"error","message":"pairing_closed"}))?;
                return Ok(());
            }
        };
        let pk_j = b64(&hello, "public_key")?;
        let nonce_j = b64(&hello, "nonce")?;
        let id_j = hello["device_id"].as_str().ok_or_else(|| bad("device_id"))?.to_string();
        let name_j = hello["device_name"].as_str().unwrap_or("Device").to_string();
        let platform_j = hello["platform"].as_str().unwrap_or("unknown").to_string();
        let pk_j: [u8; 32] = pk_j.try_into().map_err(|_| bad("public_key"))?;

        let sk = StaticSecret::random_from_rng(rand::rngs::OsRng);
        let pk = PublicKey::from(&sk);
        let nonce_h: [u8; 16] = crypto::random_bytes();
        let id_h = self.device_id();
        send_json(&mut s, &json!({"type":"pair_hello","device_id":id_h,"device_name":self.device_name(),
            "platform":PLATFORM,"port":self.port(),"public_key":B64.encode(pk.as_bytes()),"nonce":B64.encode(nonce_h)}))?;

        let proof_msg = recv_json(&mut s)?;
        let kc = crypto::code_key(&code, &nonce_j, &nonce_h);
        let t = crypto::transcript(&pk_j, pk.as_bytes(), &nonce_j, &nonce_h, &id_j, &id_h);
        let ok = proof_msg["type"] == "pair_proof" && crypto::verify_proof(&kc, b'J', &t, &b64(&proof_msg, "proof")?);
        if !ok {
            self.close_pairing(); // one wrong attempt destroys the code
            send_json(&mut s, &json!({"type":"error","message":"wrong_code"}))?;
            (self.on_event)(SyncEvent::PairingFailed("The code entered on the other device was wrong. Open pairing again for a new code.".into()));
            return Ok(());
        }
        send_json(&mut s, &json!({"type":"pair_proof","proof":B64.encode(crypto::proof(&kc, b'H', &t))}))?;
        let ss = sk.diffie_hellman(&PublicKey::from(pk_j));
        let secret = crypto::pair_secret(ss.as_bytes(), &kc, &t);
        let peer = Peer {
            device_id: id_j,
            name: name_j.clone(),
            platform: platform_j,
            secret,
            last_host: s.peer_addr().ok().map(|a| a.ip().to_string()),
            last_port: hello["port"].as_u64().filter(|p| *p > 0).map(|p| p as u16),
            cursor: 0,
            last_synced: None,
        };
        self.store.lock().unwrap().save_peer(&peer).map_err(|e| bad(&e.to_string()))?;
        self.close_pairing();
        (self.on_event)(SyncEvent::Paired(name_j));
        Ok(())
    }

    // ---------------- pairing (joiner side) ----------------
    pub fn join(self: &Arc<Self>, host: &str, port: u16, code: &str) -> Result<String, String> {
        let addr = (host, port)
            .to_socket_addrs()
            .map_err(|e| format!("Cannot resolve {host}: {e}"))?
            .next()
            .ok_or("No address")?;
        let mut s = TcpStream::connect_timeout(&addr, Duration::from_secs(5)).map_err(|e| format!("Cannot reach {host}:{port}: {e}"))?;
        s.set_read_timeout(Some(Duration::from_secs(30))).ok();
        s.set_write_timeout(Some(Duration::from_secs(30))).ok();
        let sk = StaticSecret::random_from_rng(rand::rngs::OsRng);
        let pk = PublicKey::from(&sk);
        let nonce_j: [u8; 16] = crypto::random_bytes();
        let id_j = self.device_id();
        let io = |e: io::Error| format!("Connection error: {e}");
        send_json(&mut s, &json!({"type":"pair_hello","device_id":id_j,"device_name":self.device_name(),
            "platform":PLATFORM,"port":self.port(),"public_key":B64.encode(pk.as_bytes()),"nonce":B64.encode(nonce_j)})).map_err(io)?;
        let h = recv_json(&mut s).map_err(io)?;
        if h["type"] == "error" {
            return Err(match h["message"].as_str() {
                Some("pairing_closed") => "That device is not in pairing mode. Click your name in the sidebar there, then Pair a device.".into(),
                m => format!("Pairing refused: {}", m.unwrap_or("unknown")),
            });
        }
        let pk_h: [u8; 32] = b64(&h, "public_key").map_err(io)?.try_into().map_err(|_| "Bad key")?;
        let nonce_h = b64(&h, "nonce").map_err(io)?;
        let id_h = h["device_id"].as_str().ok_or("Bad hello")?.to_string();
        let name_h = h["device_name"].as_str().unwrap_or("Device").to_string();
        let kc = crypto::code_key(code, &nonce_j, &nonce_h);
        let t = crypto::transcript(pk.as_bytes(), &pk_h, &nonce_j, &nonce_h, &id_j, &id_h);
        send_json(&mut s, &json!({"type":"pair_proof","proof":B64.encode(crypto::proof(&kc, b'J', &t))})).map_err(io)?;
        let r = recv_json(&mut s).map_err(io)?;
        if r["type"] != "pair_proof" {
            return Err("Wrong code. Ask the other device for a new code and try again.".into());
        }
        if !crypto::verify_proof(&kc, b'H', &t, &b64(&r, "proof").map_err(io)?) {
            return Err("The other device could not prove it knows the code. Pairing cancelled.".into());
        }
        let ss = sk.diffie_hellman(&PublicKey::from(pk_h));
        let peer = Peer {
            device_id: id_h,
            name: name_h.clone(),
            platform: h["platform"].as_str().unwrap_or("unknown").to_string(),
            secret: crypto::pair_secret(ss.as_bytes(), &kc, &t),
            last_host: Some(addr.ip().to_string()),
            last_port: Some(port),
            cursor: 0,
            last_synced: None,
        };
        self.store.lock().unwrap().save_peer(&peer).map_err(|e| e.to_string())?;
        (self.on_event)(SyncEvent::Paired(name_h.clone()));
        let me = self.clone();
        std::thread::spawn(move || me.sync_all());
        Ok(name_h)
    }

    pub fn unpair(&self, device_id: &str) {
        let _ = self.store.lock().unwrap().remove_peer(device_id);
        (self.on_event)(SyncEvent::StatusChanged);
    }

    // ---------------- sync ----------------
    fn candidate_addrs(&self, p: &Peer) -> Vec<SocketAddr> {
        let mut out = vec![];
        if let Some(d) = self.discovered.lock().unwrap().get(&p.device_id) {
            for ip in &d.addrs {
                out.push(SocketAddr::new(*ip, d.port));
            }
        }
        if let (Some(h), Some(port)) = (&p.last_host, p.last_port) {
            if let Ok(ip) = h.parse::<IpAddr>() {
                let a = SocketAddr::new(ip, port);
                if !out.contains(&a) {
                    out.push(a);
                }
            }
        }
        out.sort_by_key(|a| !a.is_ipv4());
        out
    }

    /// Sync with every paired device that can be reached. Returns how many succeeded.
    pub fn sync_all(self: &Arc<Self>) -> usize {
        self.sync_pass(false)
    }

    /// `automatic`: a background pass, which skips devices that are backing off after failed attempts
    /// (30 s, 1, 2, 4 … up to 10 minutes) instead of knocking on an unreachable address every time.
    fn sync_pass(self: &Arc<Self>, automatic: bool) -> usize {
        let _guard = self.syncing.lock().unwrap();
        let peers = self.peers();
        let mut ok = 0;
        let mut err = None;
        for p in peers {
            if automatic && self.backoff.lock().unwrap().get(&p.device_id).is_some_and(|(_, at)| *at > Instant::now()) {
                err = Some(format!("{}: not reachable", p.name));
                continue;
            }
            match self.sync_peer(&p) {
                Ok(()) => {
                    ok += 1;
                    self.backoff.lock().unwrap().remove(&p.device_id);
                }
                Err(e) => {
                    err = Some(format!("{}: {e}", p.name));
                    let mut b = self.backoff.lock().unwrap();
                    let n = b.get(&p.device_id).map(|(n, _)| n + 1).unwrap_or(1);
                    let wait = (30u64 << (n.min(6) - 1)).min(600);
                    b.insert(p.device_id.clone(), (n, Instant::now() + Duration::from_secs(wait)));
                }
            }
        }
        self.online.store(ok > 0, Ordering::Relaxed);
        *self.last_error.lock().unwrap() = if ok > 0 { None } else { err };
        (self.on_event)(SyncEvent::StatusChanged);
        ok
    }

    fn sync_peer(self: &Arc<Self>, p: &Peer) -> io::Result<()> {
        let addrs = self.candidate_addrs(p);
        if addrs.is_empty() {
            return Err(bad("not found on this network"));
        }
        let mut last = bad("unreachable");
        for a in addrs {
            match TcpStream::connect_timeout(&a, Duration::from_secs(3)) {
                Ok(s) => match self.initiate_sync(s, p, a) {
                    Ok(()) => return Ok(()),
                    Err(e) => last = e,
                },
                Err(e) => last = e,
            }
        }
        Err(last)
    }

    fn initiate_sync(self: &Arc<Self>, mut s: TcpStream, p: &Peer, addr: SocketAddr) -> io::Result<()> {
        s.set_read_timeout(Some(Duration::from_secs(20)))?;
        s.set_write_timeout(Some(Duration::from_secs(20)))?;
        s.set_nodelay(true).ok();
        let nonce_i: [u8; 16] = crypto::random_bytes();
        send_json(&mut s, &json!({"type":"hello","device_id":self.device_id(),"nonce":B64.encode(nonce_i),"port":self.port()}))?;
        let h = recv_json(&mut s)?;
        if h["type"] == "error" {
            return Err(bad("the other device no longer recognises this one — pair again"));
        }
        if h["device_id"].as_str() != Some(&p.device_id) {
            return Err(bad("unexpected device at that address"));
        }
        let nonce_r = b64(&h, "nonce")?;
        let (k_ir, k_ri) = crypto::session_keys(&p.secret, &nonce_i, &nonce_r);
        let mut ch = Channel { tx: k_ir, rx: k_ri, tx_n: 0, rx_n: 0 };
        ch.send(&mut s, &json!({"type":"sync","since":p.cursor}))?;
        let theirs = ch.recv(&mut s)?;
        if theirs["type"] != "changes" {
            return Err(bad("protocol error"));
        }
        let changed = self.apply_rows(&parse_rows(&theirs));
        let their_since = theirs["since"].as_i64().unwrap_or(0);
        let (mine, upto) = self.store.lock().unwrap().changes_since(their_since);
        ch.send(&mut s, &json!({"type":"changes","rows":mine,"upto":upto}))?;
        let done = ch.recv(&mut s)?;
        if done["type"] != "done" {
            return Err(bad("protocol error"));
        }
        let store = self.store.lock().unwrap();
        if let Some(mut peer) = store.peer(&p.device_id) {
            peer.cursor = peer.cursor.max(theirs["upto"].as_i64().unwrap_or(0));
            peer.last_synced = Some(now_ms());
            peer.last_host = Some(addr.ip().to_string());
            peer.last_port = Some(addr.port());
            let _ = store.save_peer(&peer);
        }
        drop(store);
        if changed {
            (self.on_event)(SyncEvent::DataChanged);
        }
        Ok(())
    }

    fn respond_sync(self: &Arc<Self>, mut s: TcpStream, hello: Value) -> io::Result<()> {
        let id = hello["device_id"].as_str().unwrap_or("").to_string();
        let Some(p) = self.store.lock().unwrap().peer(&id) else {
            send_json(&mut s, &json!({"type":"error","message":"unknown_peer"}))?;
            return Ok(());
        };
        let nonce_i = b64(&hello, "nonce")?;
        let nonce_r: [u8; 16] = crypto::random_bytes();
        send_json(&mut s, &json!({"type":"hello","device_id":self.device_id(),"nonce":B64.encode(nonce_r),"port":self.port()}))?;
        let (k_ir, k_ri) = crypto::session_keys(&p.secret, &nonce_i, &nonce_r);
        let mut ch = Channel { tx: k_ri, rx: k_ir, tx_n: 0, rx_n: 0 };
        let req = ch.recv(&mut s)?;
        if req["type"] != "sync" {
            return Err(bad("protocol error"));
        }
        let (mine, upto) = self.store.lock().unwrap().changes_since(req["since"].as_i64().unwrap_or(0));
        ch.send(&mut s, &json!({"type":"changes","since":p.cursor,"rows":mine,"upto":upto}))?;
        let theirs = ch.recv(&mut s)?;
        if theirs["type"] != "changes" {
            return Err(bad("protocol error"));
        }
        let changed = self.apply_rows(&parse_rows(&theirs));
        ch.send(&mut s, &json!({"type":"done"}))?;
        let store = self.store.lock().unwrap();
        if let Some(mut peer) = store.peer(&id) {
            peer.cursor = peer.cursor.max(theirs["upto"].as_i64().unwrap_or(0));
            peer.last_synced = Some(now_ms());
            if let Ok(a) = s.peer_addr() {
                peer.last_host = Some(a.ip().to_string());
            }
            if let Some(port) = hello["port"].as_u64().filter(|p| *p > 0) {
                peer.last_port = Some(port as u16);
            }
            let _ = store.save_peer(&peer);
        }
        drop(store);
        self.online.store(true, Ordering::Relaxed);
        if changed {
            (self.on_event)(SyncEvent::DataChanged);
        }
        (self.on_event)(SyncEvent::StatusChanged);
        Ok(())
    }

    fn apply_rows(&self, rows: &[Record]) -> bool {
        let rows: Vec<&Record> = rows.iter().filter(|r| crate::model::ALL_TABLES.contains(&r.table.as_str())).collect();
        self.store.lock().unwrap().apply_all(&rows)
    }
}

pub fn default_device_name() -> String {
    std::env::var("COMPUTERNAME")
        .or_else(|_| std::env::var("HOSTNAME"))
        .ok()
        .filter(|s| !s.is_empty())
        .unwrap_or_else(|| if cfg!(windows) { "Windows PC".into() } else { "This computer".into() })
}
