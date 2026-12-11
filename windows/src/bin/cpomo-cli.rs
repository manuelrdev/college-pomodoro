//! Headless tool for testing pairing/sync against the macOS app.
//!   cpomo-cli vectors                         print shared crypto test vectors
//!   cpomo-cli <db> serve [--pair]             listen (and open a pairing code)
//!   cpomo-cli <db> join <host> <port> <code>  pair with a host
//!   cpomo-cli <db> add <title>                add a task due today
//!   cpomo-cli <db> list                       print tasks
//!   cpomo-cli <db> sync                       sync with all paired devices
use pomodoro_core::{crypto, model, store::Store, sync::SyncService, views::Data};
use std::sync::{Arc, Mutex};

fn vectors() {
    use x25519_dalek::{PublicKey, StaticSecret};
    let sk_j = [0x11u8; 32];
    let sk_h = [0x22u8; 32];
    let pk_j = PublicKey::from(&StaticSecret::from(sk_j));
    let pk_h = PublicKey::from(&StaticSecret::from(sk_h));
    let nj = [0x33u8; 16];
    let nh = [0x44u8; 16];
    let (id_j, id_h, code) = ("joiner-device", "host-device", "k7q4-m9xp");
    let kc = crypto::code_key(code, &nj, &nh);
    let t = crypto::transcript(pk_j.as_bytes(), pk_h.as_bytes(), &nj, &nh, id_j, id_h);
    let ss = StaticSecret::from(sk_j).diffie_hellman(&pk_h);
    let s = crypto::pair_secret(ss.as_bytes(), &kc, &t);
    let (ni, nr) = ([0x55u8; 16], [0x66u8; 16]);
    let (ki, kr) = crypto::session_keys(&s, &ni, &nr);
    let plain = r#"{"type":"done"}"#;
    let v = serde_json::json!({
        "secret_j": hex::encode(sk_j), "secret_h": hex::encode(sk_h),
        "public_j": hex::encode(pk_j.as_bytes()), "public_h": hex::encode(pk_h.as_bytes()),
        "nonce_j": hex::encode(nj), "nonce_h": hex::encode(nh),
        "id_j": id_j, "id_h": id_h, "code": code,
        "code_key": hex::encode(kc), "transcript": hex::encode(t),
        "proof_j": hex::encode(crypto::proof(&kc, b'J', &t)), "proof_h": hex::encode(crypto::proof(&kc, b'H', &t)),
        "pair_secret": hex::encode(s),
        "session_nonce_i": hex::encode(ni), "session_nonce_r": hex::encode(nr),
        "key_i_to_r": hex::encode(ki), "key_r_to_i": hex::encode(kr),
        "plaintext": plain, "sealed_counter_7": hex::encode(crypto::seal(&ki, 7, plain.as_bytes())),
    });
    println!("{}", serde_json::to_string_pretty(&v).unwrap());
}

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    if args.first().map(String::as_str) == Some("vectors") {
        return vectors();
    }
    if args.len() < 2 {
        eprintln!("usage: cpomo-cli vectors | <db> serve [--pair] | <db> join <host> <port> <code> | <db> add <title> | <db> list | <db> sync");
        std::process::exit(2);
    }
    let store = Arc::new(Mutex::new(Store::open(std::path::Path::new(&args[0])).expect("open db")));
    if let Some(name) = std::env::var("CPOMO_DEVICE_NAME").ok() {
        store.lock().unwrap().set_meta("device_name", &name).unwrap();
    }
    let svc = SyncService::new(store.clone(), |e| eprintln!("event: {e:?}"));
    match args[1].as_str() {
        "serve" => {
            svc.start();
            println!("listening on port {} as {} ({})", svc.port(), svc.device_name(), svc.device_id());
            if args.get(2).map(String::as_str) == Some("--pair") {
                println!("PAIRING CODE {}", svc.open_pairing());
            }
            loop {
                std::thread::sleep(std::time::Duration::from_secs(3600));
            }
        }
        "join" => {
            svc.start(); // listen + mDNS, like the real app
            let port: u16 = args[3].parse().expect("port");
            match svc.join(&args[2], port, &args[4]) {
                Ok(name) => println!("PAIRED with {name}"),
                Err(e) => {
                    println!("PAIR FAILED: {e}");
                    std::process::exit(1)
                }
            }
            if args.get(5).map(String::as_str) == Some("--stay") {
                println!("serving on port {}", svc.port());
                loop {
                    std::thread::sleep(std::time::Duration::from_secs(3600));
                }
            }
            std::thread::sleep(std::time::Duration::from_secs(2));
        }
        "import" => {
            let text = std::fs::read_to_string(&args[2]).expect("read file");
            let v = pomodoro_core::syllabus::parse(&text).expect("parse");
            let st = store.lock().unwrap();
            println!("{}", pomodoro_core::syllabus::import(&st, &v).expect("import").message());
        }
        "add" => {
            let id = uuid::Uuid::new_v4().to_string();
            let today = chrono::Local::now().date_naive().to_string();
            let t = model::Task { title: args[2..].join(" "), due_date: Some(today), estimated_pomodoros: 2, ..Default::default() };
            store.lock().unwrap().put(model::TASKS, &id, serde_json::to_value(&t).unwrap()).unwrap();
            println!("added {id}");
        }
        "list" => {
            let d = Data::load(&store.lock().unwrap());
            for t in &d.tasks {
                println!("- [{}] {} ({:?}, {}/{} pomodoros, due {:?})", if t.is_completed { "x" } else { " " }, t.title, t.kind, t.completed_pomodoros, t.estimated_pomodoros, t.due_date);
            }
            println!("{} task(s); {} focus session(s); settings pomodoro={}m", d.tasks.len(), d.sessions.len(), d.settings.pomodoro_minutes);
        }
        "sync" => {
            let n = svc.sync_all();
            println!("SYNCED with {n} device(s); error: {:?}", svc.last_error());
        }
        other => eprintln!("unknown command {other}"),
    }
}
