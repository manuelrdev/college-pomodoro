# College Pomodoro — Shared Data Model & Wi‑Fi Sync Protocol (v1)

The macOS app (Swift/SwiftUI) and the Windows app (Rust/Slint) are separate native
programs. They share **no code**, only this contract. Both implementations must
follow it byte-for-byte; `shared/test-vectors.json` pins the cryptography so each
side can test itself against the other.

## 1. Local storage (SQLite, identical on both apps)

```sql
CREATE TABLE IF NOT EXISTS records(
  tbl TEXT NOT NULL, id TEXT NOT NULL,
  updated_at INTEGER NOT NULL,      -- Unix ms (UTC) of the last edit
  origin TEXT NOT NULL,             -- device_id that made the last edit
  deleted INTEGER NOT NULL DEFAULT 0,
  data TEXT NOT NULL,               -- JSON object (fields below)
  seq INTEGER NOT NULL,             -- local change counter (outbox position)
  PRIMARY KEY(tbl, id));
CREATE INDEX IF NOT EXISTS records_seq ON records(seq);
CREATE TABLE IF NOT EXISTS meta(key TEXT PRIMARY KEY, value TEXT NOT NULL);
CREATE TABLE IF NOT EXISTS peers(
  device_id TEXT PRIMARY KEY, name TEXT NOT NULL, platform TEXT NOT NULL,
  secret TEXT NOT NULL,             -- hex, 32-byte pair secret
  last_host TEXT, last_port INTEGER,
  cursor INTEGER NOT NULL DEFAULT 0,-- highest peer seq already applied
  last_synced INTEGER);             -- Unix ms
```

`meta` keys: `device_id` (UUID v4, generated once), `device_name`, `seq` (last used).

Every local write bumps `seq` and stamps the row with it: the set of rows with
`seq > cursor` *is* the outbox for a peer. Deletes are soft (`deleted = 1`).

Database file: macOS `~/Library/Application Support/College Pomodoro/pomodoro.sqlite3`,
Windows `%APPDATA%\College Pomodoro\pomodoro.sqlite3`.

### Tables (`tbl`) and `data` fields (snake_case JSON; unknown fields are ignored, missing ones take defaults)

| tbl | fields |
| --- | --- |
| `semesters` | `name`, `is_expanded` (bool), `sort_order` (int) |
| `courses` | `semester_id`, `name`, `color_hex` (`#RRGGBB`), `is_visible`, `sort_order` |
| `tasks` | `course_id` (string\|null), `title`, `type` (`task`\|`test`\|`week_study`), `priority` (`none`\|`low`\|`medium`\|`high`), `estimated_pomodoros`, `completed_pomodoros`, `due_date` (`YYYY-MM-DD`\|null), `is_completed`, `completed_at` (ms\|null), `is_someday`, `notes`, `sort_order`, `start_date` (`YYYY-MM-DD`\|null; the item spans start…due; a `week_study` item without it spans due…due+6), `subtasks` (list of `{id, title, done, due}`; the whole list travels with the task) |
| `focus_sessions` | `task_id`, `course_id`, `mode` (`pomodoro`\|`short_break`\|`long_break`), `duration_seconds`, `started_at` (ms), `ended_at` (ms), `background_id` — append-only |
| `settings` | single row `id = "settings"`; see `shared/defaults.json` |
| `profile` | single row `id = "profile"`: `username`, `avatar_jpeg_b64` (≤256 px JPEG), `education` (`high_school`\|`college`\|`""`), `degree_name` |

### Merge rule (Last-Write-Wins per row)

An incoming row replaces the local row when there is no local row, or
`(updated_at, origin)` of the incoming row is greater than the local one
(compare `updated_at` numerically, then `origin` as a byte string). When it
replaces, it receives a new local `seq` so it propagates onward. Focus sessions
are immutable: different ids never collide, so both devices' study time merges.

## 2. Transport

TCP, port **47821** (falls back to any free port). Every frame is a 4-byte
big-endian length followed by the payload (max 16 MiB).

Discovery: Bonjour/mDNS service type `_cpomo._tcp.local.`, instance name = device
name, TXT `id=<device_id>`, `v=1`. A manual `host:port` entry is always offered
too (useful when a firewall blocks mDNS).

## 3. Pairing with a code (once per device pair)

The **host** opens "Pair a device" and shows an 8‑character code such as
`K7Q4-M9XP` (alphabet `23456789ABCDEFGHJKMNPQRSTUVWXYZ`, valid 3 minutes,
destroyed after one wrong attempt). The **joiner** picks the host and types it.

Normalised code = uppercase, `-` and spaces removed. All JSON byte fields are
standard base64.

```
J→H  {"type":"pair_hello","device_id","device_name","platform","port","public_key","nonce"}   (X25519 pub, 16-byte nonce)
H→J  {"type":"pair_hello", ...same fields...}
J→H  {"type":"pair_proof","proof": HMAC-SHA256(Kc, "J" || T)}
H→J  {"type":"pair_proof","proof": HMAC-SHA256(Kc, "H" || T)}   or {"type":"error","message"}
```

```
Kc = PBKDF2-HMAC-SHA256(code, salt = "cpomo-pair-v1" || nonceJ || nonceH, 200000 iterations, 32 bytes)
T  = SHA256("cpomo-pair-v1" || pkJ || pkH || nonceJ || nonceH || idJ || 0x00 || idH)
ss = X25519(own secret, peer public)
S  = HKDF-SHA256(ikm = ss, salt = Kc, info = "cpomo-pair-secret-v1" || T, 32 bytes)   -- stored pair secret
```

X25519 protects against eavesdroppers; the code-keyed proofs stop a
man-in-the-middle (one online guess, then the code is void). The slow KDF and
~40-bit code make offline guessing impractical inside the 3‑minute window.

## 4. Sync session (any time, either side may start it)

```
I→R  {"type":"hello","device_id","nonce","port"}  plaintext, 16-byte nonce
R→I  {"type":"hello","device_id","nonce","port"}       or {"type":"error","message":"unknown_peer"}
okm  = HKDF-SHA256(ikm = S, salt = nonceI || nonceR, info = "cpomo-session-v1", 64 bytes)
k_IR = okm[0..32], k_RI = okm[32..64]
```

All following frames are ChaCha20‑Poly1305 ciphertext‖tag, key per direction,
nonce = 4 zero bytes ‖ u64 big-endian message counter (starts at 0), empty AAD.

```
I→R  {"type":"sync","since": I's cursor for R}
R→I  {"type":"changes","since": R's cursor for I,"rows":[...],"upto": n}
I→R  {"type":"changes","rows":[...],"upto": n}
R→I  {"type":"done"}
```

`port` is the sender's own listening port, so a device reached only by IP
(mDNS blocked) can still be called back later.

Rows are `{"table","id","updated_at","origin","deleted","data":{...}}` with
`since < seq <= upto`. After applying a `changes` message each side sets its
cursor for the peer to `upto`.

Apps sync on launch, on "Sync Now", every 30 s while a paired peer is reachable,
and ~2 s after local edits.

## 5. Cloud folder sync (works on any network)

Besides Wi‑Fi, both apps can sync through a folder that a cloud service keeps in step
between computers: **iCloud Drive** (iCloud for Windows on the PC) or **Google Drive**
(Google Drive for desktop), or any folder the user picks. The service moves files; the
apps never talk to it directly, need no account of their own and store no tokens.

```
<root>/College Pomodoro Sync/devices/<device_id>.json
```

Each device writes **only its own file** (written to `.<device_id>.tmp`, then renamed),
so the cloud service never sees two writers on one file and makes no conflict copies:

```json
{"format": 1, "app": "College Pomodoro", "device_id": "...", "device_name": "...",
 "platform": "macos" | "windows", "updated_at": <ms>, "rows": [ <every row, as in §4> ]}
```

`rows` is the device's whole `records` table (soft-deleted rows included, so deletions
spread). Every ~15 s, ~2 s after local edits and on "Sync Now", a device reads each other
device's file whose `updated_at` it has not merged yet (`meta` key `cloud_seen_<id>`),
applies its rows with the Last-Write-Wins rule of §1, then rewrites its own file if its
`seq` moved since the last write (`meta` key `cloud_written_seq`). The device list in
Profile & Sync comes from these files. Device-local `meta` keys: `cloud_provider`
(`none`|`icloud`|`gdrive`|`folder`) and `cloud_root` (the folder that contains
`College Pomodoro Sync`). Files are plain JSON inside the user's own cloud storage.

Default roots: macOS `~/Library/Mobile Documents/com~apple~CloudDocs` (iCloud Drive) and
`~/Library/CloudStorage/GoogleDrive-<account>/My Drive`; Windows `%USERPROFILE%\iCloudDrive`
and `<drive>:\My Drive` (Google Drive for desktop). Otherwise the user picks the folder.
