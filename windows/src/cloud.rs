//! Folder-based cloud sync (docs/PROTOCOL.md §5): works across any network through a folder that
//! iCloud Drive (iCloud for Windows) or Google Drive (desktop app) keeps in step between computers.
//! Each device writes only its own snapshot file; every device merges the others' snapshots with
//! the usual Last-Write-Wins rule. Same format as the Mac app's CloudSync.swift.
use crate::model::{Record, ALL_TABLES};
use crate::store::{now_ms, Store};
use crate::sync::SyncEvent;
use serde_json::{json, Value};
use std::collections::HashMap;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, AtomicI64, Ordering};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

pub const FOLDER_NAME: &str = "College Pomodoro Sync";
pub const FORMAT: i64 = 1;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Provider {
    None,
    ICloud,
    GDrive,
    Folder,
}
impl Provider {
    pub fn as_str(self) -> &'static str {
        match self {
            Provider::None => "none",
            Provider::ICloud => "icloud",
            Provider::GDrive => "gdrive",
            Provider::Folder => "folder",
        }
    }
    pub fn parse(s: &str) -> Provider {
        match s {
            "icloud" => Provider::ICloud,
            "gdrive" => Provider::GDrive,
            "folder" => Provider::Folder,
            _ => Provider::None,
        }
    }
}

#[derive(Clone, Debug, PartialEq)]
pub enum Status {
    NotConnected,
    Syncing,
    Synced(i64),
    Issue(String),
}

#[derive(Clone, Debug)]
pub struct Device {
    pub id: String,
    pub name: String,
    pub platform: String,
    pub updated_at: i64,
    pub is_this: bool,
}

pub struct CloudSync {
    pub store: Arc<Mutex<Store>>,
    device_name: Box<dyn Fn() -> String + Send + Sync>,
    on_event: Box<dyn Fn(SyncEvent) + Send + Sync>,
    state: Mutex<(Status, Vec<Device>)>,
    dirty_at: Mutex<Option<Instant>>,
    force: AtomicBool,
    cycle_lock: Mutex<()>,
    last_cycle: AtomicI64,
    /// Other devices' snapshot files as last read (modification time and size), with what they said.
    file_cache: Mutex<HashMap<String, ((Option<std::time::SystemTime>, u64), Device)>>,
}

/// iCloud for Windows: %USERPROFILE%\iCloudDrive. (On a Mac build: the iCloud Drive folder.)
pub fn icloud_root() -> Option<PathBuf> {
    let home = dirs_home()?;
    let candidates = if cfg!(windows) {
        vec![home.join("iCloudDrive")]
    } else {
        vec![home.join("Library/Mobile Documents/com~apple~CloudDocs")]
    };
    candidates.into_iter().find(|p| p.is_dir())
}

/// Google Drive for desktop: a virtual drive (usually G:\My Drive) or a folder under the profile.
pub fn gdrive_roots() -> Vec<PathBuf> {
    let mut out = vec![];
    let names = ["My Drive", "Meine Ablage", "Mi unidad", "Mon Drive", "Meu Drive", "Il mio Drive"];
    if cfg!(windows) {
        for letter in b'D'..=b'Z' {
            for n in names {
                let p = PathBuf::from(format!("{}:\\{}", letter as char, n));
                if p.is_dir() {
                    out.push(p);
                }
            }
        }
        if let Some(h) = dirs_home() {
            for p in [h.join("Google Drive").join("My Drive"), h.join("My Drive"), h.join("Google Drive")] {
                if p.is_dir() && !out.contains(&p) {
                    out.push(p);
                }
            }
        }
    } else if let Some(h) = dirs_home() {
        if let Ok(rd) = std::fs::read_dir(h.join("Library/CloudStorage")) {
            for e in rd.flatten() {
                if e.file_name().to_string_lossy().starts_with("GoogleDrive-") {
                    let d = e.path();
                    out.push(names.iter().map(|n| d.join(n)).find(|p| p.is_dir()).unwrap_or(d));
                }
            }
        }
    }
    out
}

fn dirs_home() -> Option<PathBuf> {
    std::env::var_os(if cfg!(windows) { "USERPROFILE" } else { "HOME" }).map(PathBuf::from)
}

impl CloudSync {
    pub fn new(
        store: Arc<Mutex<Store>>,
        device_name: impl Fn() -> String + Send + Sync + 'static,
        on_event: impl Fn(SyncEvent) + Send + Sync + 'static,
    ) -> Arc<Self> {
        Arc::new(CloudSync {
            store,
            device_name: Box::new(device_name),
            on_event: Box::new(on_event),
            state: Mutex::new((Status::NotConnected, vec![])),
            dirty_at: Mutex::new(None),
            force: AtomicBool::new(false),
            cycle_lock: Mutex::new(()),
            last_cycle: AtomicI64::new(0),
            file_cache: Mutex::new(HashMap::new()),
        })
    }

    fn meta(&self, k: &str) -> Option<String> {
        self.store.lock().unwrap().meta(k)
    }
    fn set_meta(&self, k: &str, v: &str) {
        let _ = self.store.lock().unwrap().set_meta(k, v);
    }

    pub fn provider(&self) -> Provider {
        Provider::parse(&self.meta("cloud_provider").unwrap_or_default())
    }
    pub fn root(&self) -> Option<PathBuf> {
        self.meta("cloud_root").filter(|s| !s.is_empty()).map(PathBuf::from)
    }
    pub fn sync_folder(&self) -> Option<PathBuf> {
        self.root().map(|r| r.join(FOLDER_NAME))
    }
    pub fn status(&self) -> Status {
        self.state.lock().unwrap().0.clone()
    }
    pub fn devices(&self) -> Vec<Device> {
        self.state.lock().unwrap().1.clone()
    }

    pub fn connect(self: &Arc<Self>, p: Provider, root: &Path) -> Result<(), String> {
        std::fs::create_dir_all(root.join(FOLDER_NAME).join("devices")).map_err(|e| format!("Can't use that folder: {e}"))?;
        self.set_meta("cloud_provider", p.as_str());
        self.set_meta("cloud_root", &root.to_string_lossy());
        self.set_meta("cloud_written_seq", "0");
        self.sync_now();
        Ok(())
    }

    pub fn disconnect(&self) {
        self.set_meta("cloud_provider", "none");
        self.set_meta("cloud_root", "");
        *self.state.lock().unwrap() = (Status::NotConnected, vec![]);
        (self.on_event)(SyncEvent::StatusChanged);
    }

    pub fn mark_dirty(&self) {
        let mut d = self.dirty_at.lock().unwrap();
        if d.is_none() {
            *d = Some(Instant::now());
        }
    }

    pub fn sync_now(self: &Arc<Self>) {
        self.force.store(true, Ordering::SeqCst);
        let me = self.clone();
        std::thread::spawn(move || me.cycle(true));
    }

    pub fn start(self: &Arc<Self>) {
        let me = self.clone();
        std::thread::spawn(move || {
            std::thread::sleep(Duration::from_millis(1500));
            me.cycle(true);
            let mut last = Instant::now();
            loop {
                std::thread::sleep(Duration::from_secs(1));
                let due = {
                    let mut d = me.dirty_at.lock().unwrap();
                    match *d {
                        Some(t) if t.elapsed() > Duration::from_secs(2) => {
                            *d = None;
                            true
                        }
                        _ => false,
                    }
                };
                if due || last.elapsed() > Duration::from_secs(15) {
                    me.cycle(false);
                    last = Instant::now();
                }
            }
        });
    }

    fn set_issue(&self, m: &str) {
        self.state.lock().unwrap().0 = Status::Issue(m.into());
        (self.on_event)(SyncEvent::StatusChanged);
    }

    /// Read everyone else's snapshot (merging what is newer), then write ours if anything changed.
    pub fn cycle(&self, force: bool) {
        let Some(folder) = self.sync_folder().map(|f| f.join("devices")) else {
            self.state.lock().unwrap().0 = Status::NotConnected;
            return;
        };
        if self.provider() == Provider::None {
            self.state.lock().unwrap().0 = Status::NotConnected;
            return;
        }
        let _g = self.cycle_lock.lock().unwrap();
        if force {
            self.state.lock().unwrap().0 = Status::Syncing;
            (self.on_event)(SyncEvent::StatusChanged);
        }
        if std::fs::create_dir_all(&folder).is_err() {
            return self.set_issue("Sync folder is unavailable");
        }
        let my_id = self.store.lock().unwrap().device_id.clone();
        let mut changed = false;
        let mut devs = vec![];
        for e in std::fs::read_dir(&folder).map(|r| r.flatten().collect::<Vec<_>>()).unwrap_or_default() {
            let name = e.file_name().to_string_lossy().to_string();
            let Some(id) = name.strip_suffix(".json").filter(|n| !n.starts_with('.')) else { continue };
            if id == my_id {
                continue;
            }
            // An unchanged file (same modification time and size) is not read and parsed again.
            let stamp = e.metadata().ok().map(|m| (m.modified().ok(), m.len()));
            if !force {
                if let (Some(st), Some((cst, dev))) = (stamp, self.file_cache.lock().unwrap().get(id).cloned()) {
                    if st == cst {
                        devs.push(dev);
                        continue;
                    }
                }
            }
            let Ok(bytes) = std::fs::read(e.path()) else { continue };
            let Ok(o) = serde_json::from_slice::<Value>(&bytes) else { continue };
            let upd = o["updated_at"].as_i64().unwrap_or(0);
            let dev = Device {
                id: id.to_string(),
                name: o["device_name"].as_str().unwrap_or("Device").to_string(),
                platform: o["platform"].as_str().unwrap_or("").to_string(),
                updated_at: upd,
                is_this: false,
            };
            if let Some(st) = stamp {
                self.file_cache.lock().unwrap().insert(id.to_string(), (st, dev.clone()));
            }
            devs.push(dev);
            let seen_key = format!("cloud_seen_{id}");
            if !force && self.meta(&seen_key).and_then(|s| s.parse::<i64>().ok()) == Some(upd) {
                continue;
            }
            let rows: Vec<Record> = o["rows"]
                .as_array()
                .map(|a| a.iter().filter_map(|r| serde_json::from_value(r.clone()).ok()).collect())
                .unwrap_or_default();
            {
                let store = self.store.lock().unwrap();
                let rows: Vec<&Record> = rows.iter().filter(|r| ALL_TABLES.contains(&r.table.as_str())).collect();
                changed |= store.apply_all(&rows);
                let _ = store.set_meta(&seen_key, &upd.to_string());
            }
        }
        let now = now_ms();
        let mine = folder.join(format!("{my_id}.json"));
        let (seq, written) = {
            let s = self.store.lock().unwrap();
            (s.max_seq(), s.meta("cloud_written_seq").and_then(|v| v.parse::<i64>().ok()))
        };
        if force || changed || written != Some(seq) || !mine.exists() {
            let rows = self.store.lock().unwrap().changes_since(0).0;
            let o = json!({"format": FORMAT, "app": "College Pomodoro", "device_id": my_id,
                "device_name": (self.device_name)(), "platform": "windows", "updated_at": now, "rows": rows});
            let tmp = folder.join(format!(".{my_id}.tmp"));
            // Write a temporary file, flush it to disk, then rename it over the old snapshot in one step:
            // other devices see the old file or the new one, never a half-written one.
            let write = || -> std::io::Result<()> {
                use std::io::Write;
                let mut f = std::fs::File::create(&tmp)?;
                f.write_all(&serde_json::to_vec(&o).unwrap_or_default())?;
                f.sync_all()
            };
            let ok = write().is_ok()
                && (std::fs::rename(&tmp, &mine).is_ok() || (std::fs::remove_file(&mine).is_ok() && std::fs::rename(&tmp, &mine).is_ok()));
            if !ok {
                return self.set_issue("Can't write to the sync folder");
            }
            self.set_meta("cloud_written_seq", &seq.to_string());
        }
        devs.insert(0, Device { id: my_id, name: (self.device_name)(), platform: "windows".into(), updated_at: now, is_this: true });
        self.set_meta("cloud_last_sync", &now.to_string());
        self.last_cycle.store(now, Ordering::SeqCst);
        *self.state.lock().unwrap() = (Status::Synced(now), devs);
        if changed {
            (self.on_event)(SyncEvent::DataChanged);
        }
        (self.on_event)(SyncEvent::StatusChanged);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Two devices sharing one folder converge (and the second sees the first's edits).
    #[test]
    fn two_devices_converge_through_a_folder() {
        let tmp = std::env::temp_dir().join(format!("cpomo-cloud-{}", now_ms()));
        let a = Arc::new(Mutex::new(Store::open(&tmp.join("a.sqlite3")).unwrap()));
        let b = Arc::new(Mutex::new(Store::open(&tmp.join("b.sqlite3")).unwrap()));
        a.lock().unwrap().put("courses", "c1", json!({"name": "Calculus", "color_hex": "#112233"})).unwrap();
        let ca = CloudSync::new(a.clone(), || "A".into(), |_| {});
        let cb = CloudSync::new(b.clone(), || "B".into(), |_| {});
        let root = tmp.join("cloud");
        std::fs::create_dir_all(root.join(FOLDER_NAME).join("devices")).unwrap();
        for c in [&ca, &cb] {
            c.set_meta("cloud_provider", "folder");
            c.set_meta("cloud_root", &root.to_string_lossy());
        }
        ca.cycle(false);
        cb.cycle(false);
        assert_eq!(b.lock().unwrap().get("courses", "c1").unwrap().data["name"], "Calculus");
        b.lock().unwrap().put("courses", "c1", json!({"name": "Calculus II", "color_hex": "#112233"})).unwrap();
        cb.cycle(false);
        ca.cycle(false);
        assert_eq!(a.lock().unwrap().get("courses", "c1").unwrap().data["name"], "Calculus II");
        assert_eq!(ca.devices().len(), 2);
        let _ = std::fs::remove_dir_all(&tmp);
    }
}

#[cfg(test)]
mod interop {
    use super::*;
    /// With CPOMO_CLOUD_DIR pointing at a folder the Mac test wrote, a Windows store picks up its data.
    #[test]
    fn reads_mac_snapshot() {
        let Some(dir) = std::env::var_os("CPOMO_CLOUD_DIR") else { return };
        let tmp = std::env::temp_dir().join(format!("cpomo-interop-{}", now_ms()));
        let w = Arc::new(Mutex::new(Store::open(&tmp.join("w.sqlite3")).unwrap()));
        let c = CloudSync::new(w.clone(), || "PC".into(), |_| {});
        c.set_meta("cloud_provider", "folder");
        c.set_meta("cloud_root", &PathBuf::from(dir).to_string_lossy());
        c.cycle(false);
        assert_eq!(w.lock().unwrap().get("courses", "c1").unwrap().data["name"], "Calculus II");
        assert!(c.devices().iter().any(|d| d.platform == "macos"));
    }
}
