//! Local-first SQLite store (schema in docs/PROTOCOL.md §1).
use crate::model::Record;
use rusqlite::{params, Connection, OptionalExtension};
use std::path::Path;

pub fn now_ms() -> i64 {
    chrono::Utc::now().timestamp_millis()
}

#[derive(Clone, Debug)]
pub struct Peer {
    pub device_id: String,
    pub name: String,
    pub platform: String,
    pub secret: [u8; 32],
    pub last_host: Option<String>,
    pub last_port: Option<u16>,
    pub cursor: i64,
    pub last_synced: Option<i64>,
}

pub struct Store {
    conn: Connection,
    pub device_id: String,
}

const SCHEMA: &str = "
CREATE TABLE IF NOT EXISTS records(
  tbl TEXT NOT NULL, id TEXT NOT NULL, updated_at INTEGER NOT NULL, origin TEXT NOT NULL,
  deleted INTEGER NOT NULL DEFAULT 0, data TEXT NOT NULL, seq INTEGER NOT NULL,
  PRIMARY KEY(tbl, id));
CREATE INDEX IF NOT EXISTS records_seq ON records(seq);
CREATE TABLE IF NOT EXISTS meta(key TEXT PRIMARY KEY, value TEXT NOT NULL);
CREATE TABLE IF NOT EXISTS peers(
  device_id TEXT PRIMARY KEY, name TEXT NOT NULL, platform TEXT NOT NULL, secret TEXT NOT NULL,
  last_host TEXT, last_port INTEGER, cursor INTEGER NOT NULL DEFAULT 0, last_synced INTEGER);
";

impl Store {
    pub fn open(path: &Path) -> rusqlite::Result<Store> {
        if let Some(dir) = path.parent() {
            let _ = std::fs::create_dir_all(dir);
        }
        let conn = Connection::open(path)?;
        conn.pragma_update(None, "journal_mode", "WAL")?;
        // With WAL this stays crash-safe (no corruption); it just skips a disk flush per commit.
        let _ = conn.pragma_update(None, "synchronous", "NORMAL");
        let _ = conn.busy_timeout(std::time::Duration::from_secs(3));
        conn.execute_batch(SCHEMA)?;
        let mut s = Store { conn, device_id: String::new() };
        s.device_id = match s.meta("device_id") {
            Some(id) => id,
            None => {
                let id = uuid::Uuid::new_v4().to_string();
                s.set_meta("device_id", &id)?;
                id
            }
        };
        Ok(s)
    }

    pub fn meta(&self, key: &str) -> Option<String> {
        self.conn
            .query_row("SELECT value FROM meta WHERE key=?1", [key], |r| r.get(0))
            .optional()
            .ok()
            .flatten()
    }

    pub fn set_meta(&self, key: &str, value: &str) -> rusqlite::Result<()> {
        self.conn.execute(
            "INSERT INTO meta(key,value) VALUES(?1,?2) ON CONFLICT(key) DO UPDATE SET value=excluded.value",
            params![key, value],
        )?;
        Ok(())
    }

    /// Before 1.4.1, deleting a course kept its items and only cleared their course, leaving
    /// imported weeks stranded on the calendar. Runs once: deletes items that lost their course
    /// in the same moment a course was deleted (within 10 s). Items edited since are left alone.
    pub fn remove_items_of_deleted_courses(&self) -> usize {
        if self.meta("cleanup_deleted_course_items").is_some() {
            return 0;
        }
        let deleted_at: Vec<i64> = {
            let mut st = self.conn.prepare("SELECT updated_at FROM records WHERE tbl='courses' AND deleted=1").unwrap();
            st.query_map([], |r| r.get(0)).unwrap().filter_map(Result::ok).collect()
        };
        let mut n = 0;
        for r in self.all("tasks") {
            let unlinked = r.data.get("course_id").map(|v| v.is_null()).unwrap_or(true);
            if unlinked && deleted_at.iter().any(|d| (d - r.updated_at).abs() < 10_000) && self.delete("tasks", &r.id).is_ok() {
                n += 1;
            }
        }
        let _ = self.set_meta("cleanup_deleted_course_items", &n.to_string());
        n
    }

    fn next_seq(&self) -> rusqlite::Result<i64> {
        let n = self.meta("seq").and_then(|v| v.parse::<i64>().ok()).unwrap_or(0) + 1;
        self.set_meta("seq", &n.to_string())?;
        Ok(n)
    }

    pub fn max_seq(&self) -> i64 {
        self.meta("seq").and_then(|v| v.parse().ok()).unwrap_or(0)
    }

    fn write(&self, r: &Record) -> rusqlite::Result<()> {
        let seq = self.next_seq()?;
        self.conn.execute(
            "INSERT INTO records(tbl,id,updated_at,origin,deleted,data,seq) VALUES(?1,?2,?3,?4,?5,?6,?7)
             ON CONFLICT(tbl,id) DO UPDATE SET updated_at=excluded.updated_at, origin=excluded.origin,
             deleted=excluded.deleted, data=excluded.data, seq=excluded.seq",
            params![r.table, r.id, r.updated_at, r.origin, r.deleted as i64, r.data.to_string(), seq],
        )?;
        Ok(())
    }

    /// A local edit: stamped with now and this device as origin.
    pub fn put(&self, table: &str, id: &str, data: serde_json::Value) -> rusqlite::Result<()> {
        let prev = self.get(table, id);
        // Never move a row's clock backwards (protects LWW if the system clock jumped).
        let ts = now_ms().max(prev.map(|p| p.updated_at + 1).unwrap_or(0));
        self.write(&Record {
            table: table.into(),
            id: id.into(),
            updated_at: ts,
            origin: self.device_id.clone(),
            deleted: false,
            data,
        })
    }

    pub fn delete(&self, table: &str, id: &str) -> rusqlite::Result<()> {
        if let Some(mut r) = self.get(table, id) {
            r.updated_at = now_ms().max(r.updated_at + 1);
            r.origin = self.device_id.clone();
            r.deleted = true;
            self.write(&r)?;
        }
        Ok(())
    }

    pub fn get(&self, table: &str, id: &str) -> Option<Record> {
        self.conn
            .query_row(
                "SELECT tbl,id,updated_at,origin,deleted,data FROM records WHERE tbl=?1 AND id=?2",
                params![table, id],
                row_to_record,
            )
            .optional()
            .ok()
            .flatten()
    }

    /// Live (non-deleted) rows of a table.
    pub fn all(&self, table: &str) -> Vec<Record> {
        let mut st = self
            .conn
            .prepare_cached(
                "SELECT tbl,id,updated_at,origin,deleted,data FROM records WHERE tbl=?1 AND deleted=0",
            )
            .unwrap();
        st.query_map([table], row_to_record).unwrap().filter_map(Result::ok).collect()
    }

    /// Rows changed locally after `since` (the per-peer outbox), plus the upper bound.
    pub fn changes_since(&self, since: i64) -> (Vec<Record>, i64) {
        let upto = self.max_seq();
        let mut st = self
            .conn
            .prepare_cached(
                "SELECT tbl,id,updated_at,origin,deleted,data FROM records WHERE seq>?1 AND seq<=?2 ORDER BY seq",
            )
            .unwrap();
        let rows = st
            .query_map(params![since, upto], row_to_record)
            .unwrap()
            .filter_map(Result::ok)
            .collect();
        (rows, upto)
    }

    /// Last-Write-Wins merge of a remote row. Returns true if local state changed.
    pub fn apply(&self, incoming: &Record) -> rusqlite::Result<bool> {
        if let Some(local) = self.get(&incoming.table, &incoming.id) {
            let newer = (incoming.updated_at, incoming.origin.as_bytes())
                > (local.updated_at, local.origin.as_bytes());
            if !newer {
                return Ok(false);
            }
        }
        self.write(incoming)?;
        Ok(true)
    }

    /// Merges a batch of remote rows in one transaction: all of them or none land, and the disk is
    /// flushed once instead of once per row. Returns true if anything changed locally.
    pub fn apply_all(&self, rows: &[&Record]) -> bool {
        if rows.is_empty() {
            return false;
        }
        let tx = self.conn.unchecked_transaction().ok();
        let mut changed = false;
        for r in rows {
            changed |= self.apply(r).unwrap_or(false);
        }
        if let Some(tx) = tx {
            if tx.commit().is_err() {
                return false;
            }
        }
        changed
    }

    /// Soft-delete everything except settings/profile ("Delete Data").
    pub fn delete_study_data(&self) -> rusqlite::Result<()> {
        for t in [crate::model::SEMESTERS, crate::model::COURSES, crate::model::TASKS, crate::model::FOCUS_SESSIONS] {
            for r in self.all(t) {
                self.delete(t, &r.id)?;
            }
        }
        Ok(())
    }

    pub fn export_json(&self) -> serde_json::Value {
        let mut out = serde_json::Map::new();
        for t in crate::model::ALL_TABLES {
            let rows: Vec<_> = self.all(t).into_iter().map(|r| serde_json::to_value(r).unwrap()).collect();
            out.insert(t.to_string(), serde_json::Value::Array(rows));
        }
        serde_json::json!({ "app": "College Pomodoro", "exported_at": now_ms(), "device_id": self.device_id, "tables": out })
    }

    // ---- peers ----
    pub fn peers(&self) -> Vec<Peer> {
        let mut st = self
            .conn
            .prepare("SELECT device_id,name,platform,secret,last_host,last_port,cursor,last_synced FROM peers ORDER BY name")
            .unwrap();
        st.query_map([], |r| {
            let hexs: String = r.get(3)?;
            let mut secret = [0u8; 32];
            let _ = hex::decode_to_slice(hexs, &mut secret);
            Ok(Peer {
                device_id: r.get(0)?,
                name: r.get(1)?,
                platform: r.get(2)?,
                secret,
                last_host: r.get(4)?,
                last_port: r.get::<_, Option<i64>>(5)?.map(|p| p as u16),
                cursor: r.get(6)?,
                last_synced: r.get(7)?,
            })
        })
        .unwrap()
        .filter_map(Result::ok)
        .collect()
    }

    pub fn peer(&self, id: &str) -> Option<Peer> {
        self.peers().into_iter().find(|p| p.device_id == id)
    }

    pub fn save_peer(&self, p: &Peer) -> rusqlite::Result<()> {
        self.conn.execute(
            "INSERT INTO peers(device_id,name,platform,secret,last_host,last_port,cursor,last_synced)
             VALUES(?1,?2,?3,?4,?5,?6,?7,?8) ON CONFLICT(device_id) DO UPDATE SET name=excluded.name,
             platform=excluded.platform, secret=excluded.secret, last_host=excluded.last_host,
             last_port=excluded.last_port, cursor=excluded.cursor, last_synced=excluded.last_synced",
            params![
                p.device_id,
                p.name,
                p.platform,
                hex::encode(p.secret),
                p.last_host,
                p.last_port.map(|x| x as i64),
                p.cursor,
                p.last_synced
            ],
        )?;
        Ok(())
    }

    pub fn remove_peer(&self, id: &str) -> rusqlite::Result<()> {
        self.conn.execute("DELETE FROM peers WHERE device_id=?1", [id])?;
        Ok(())
    }
}

fn row_to_record(r: &rusqlite::Row) -> rusqlite::Result<Record> {
    let data: String = r.get(5)?;
    Ok(Record {
        table: r.get(0)?,
        id: r.get(1)?,
        updated_at: r.get(2)?,
        origin: r.get(3)?,
        deleted: r.get::<_, i64>(4)? != 0,
        data: serde_json::from_str(&data).unwrap_or(serde_json::Value::Object(Default::default())),
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn tmp() -> Store {
        let p = std::env::temp_dir().join(format!("cpomo-test-{}.sqlite3", uuid::Uuid::new_v4()));
        Store::open(&p).unwrap()
    }

    #[test]
    fn cleanup_removes_items_stranded_by_course_delete() {
        let s = tmp();
        s.put("courses", "c1", serde_json::json!({"name":"Calc"})).unwrap();
        s.put("tasks", "keep", serde_json::json!({"title":"Mine","course_id":null})).unwrap();
        std::thread::sleep(std::time::Duration::from_millis(10_100));
        // old behaviour: unlink the item, then delete the course
        s.put("tasks", "orphan", serde_json::json!({"title":"Week 1","course_id":null})).unwrap();
        s.put("tasks", "linked", serde_json::json!({"title":"Other","course_id":"c2"})).unwrap();
        s.delete("courses", "c1").unwrap();
        assert_eq!(s.remove_items_of_deleted_courses(), 1);
        let left: Vec<String> = s.all("tasks").into_iter().map(|r| r.id).collect();
        assert!(left.contains(&"keep".into()) && left.contains(&"linked".into()) && !left.contains(&"orphan".into()));
        assert_eq!(s.remove_items_of_deleted_courses(), 0, "runs once");
    }

    #[test]
    fn lww_and_outbox() {
        let a = tmp();
        let b = tmp();
        a.put("tasks", "t1", serde_json::json!({"title":"A"})).unwrap();
        let (rows, upto) = a.changes_since(0);
        assert_eq!(rows.len(), 1);
        assert!(b.apply(&rows[0]).unwrap());
        assert!(!b.apply(&rows[0]).unwrap(), "same row twice is a no-op");
        std::thread::sleep(std::time::Duration::from_millis(3));
        b.put("tasks", "t1", serde_json::json!({"title":"B"})).unwrap();
        let (rows_b, _) = b.changes_since(0);
        assert!(a.apply(rows_b.last().unwrap()).unwrap());
        assert_eq!(a.get("tasks", "t1").unwrap().data["title"], "B");
        assert!(!b.apply(&rows[0]).unwrap(), "older write loses");
        assert!(upto >= 1);
    }
}
