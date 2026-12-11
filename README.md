# College Pomodoro & Semester Study Planner

**Download:** https://manuelrdev.github.io/college-pomodoro/ (Windows and Mac tabs)

Two native apps that share one data contract and sync through iCloud Drive or Google Drive on any network, or directly over Wi‑Fi with a pairing code:

| | macOS | Windows |
| --- | --- | --- |
| Language / UI | Swift 6 + SwiftUI | Rust + Slint |
| Folder | `macos/` | `windows/` |
| Data | `~/Library/Application Support/College Pomodoro/` | `%APPDATA%\College Pomodoro\` |
| Tray / menu bar timer | MenuBarExtra | System tray icon |

The shared contract lives in `docs/PROTOCOL.md` (SQLite schema, Last-Write-Wins merge,
pairing + sync wire format) and `shared/` (default settings, background scenes, crypto
test vectors). Both apps run `shared/test-vectors.json` in their unit tests so the
cryptography stays byte-identical.

## Features

- First launch shows an introduction, then asks your name, whether you're a high school or college student, your degree name and an optional photo.
- Your name and photo sit at the top of the sidebar and open **Profile & Sync** (profile, account, pairing, Delete Data). The Settings gear on the right holds every other setting.
- The app opens on the monthly Calendar.
- Navigation drawer: search, smart lists (Today, Tomorrow, This Week, Next 7 Days, Planned, Someday, Events, Completed, Overdue, All, priorities), Calendar, collapsible semester folders with color-coded courses and remaining time and task counts.
- Today and course views: a 4-metric summary, a quick-add bar (Task/Test/Week Study, 1–5 pomodoros, course, due date), a task list grouped by course, and a floating mini-timer pill.
- Monthly calendar with filter chips, course event bars, a `+` quick-add on each day, and a click-to-edit with **Start Focus**.
- Focus timer: procedural nature backgrounds that rotate every session and recolor the whole app (M3 tonal palette from the scene), a tick-mark dial, Pomodoro / Short / Long break / Stopwatch modes, synthesized white noise (rain, forest, café, brown, white) and alarm chimes, and a status panel with today's focus time, a Today queue, and a focus-records timeline (plus optional Ranking and Forest cards).
- Settings with 5 tabs: General, Pomodoro Timer, Projects, Appearance & Theme, and About (shortcuts, JSON backup export).

There is no cloud and no account. The Account tab therefore has no email, password, or "Delete Account" items.

## Importing a syllabus

1. In the app, click **Import** at the bottom of the sidebar, then **Copy AI prompt**. The prompt is also in [`shared/syllabus-prompt.md`](shared/syllabus-prompt.md) and on the downloads page.
2. In any AI chat (ChatGPT, Gemini, Claude, Copilot…), attach your syllabus PDF, paste the prompt and send.
3. Save the JSON it answers with as a `.json` file and choose it in **Import**, or paste it in. Exams, midterms, finals and quizzes become **Tests** and everything else becomes **Tasks**, each on its due date. Items without a date go to **Someday**.

The format is `college-pomodoro-syllabus` version 1; see the prompt and [`shared/syllabus-example.json`](shared/syllabus-example.json).

## Cloud Sync (any network)

1. Install the same cloud service on both computers: **iCloud Drive** (built into the Mac; iCloud for Windows on the PC) or **Google Drive for desktop**.
2. On each computer, click **your name at the top of the sidebar** and press **Connect** on iCloud Drive or Google Drive. If the app can't find the folder, it asks you to choose it. Choose the same service on both computers.
3. Each computer writes its data to `College Pomodoro Sync` in that folder and reads the other one's. They sync on launch, every 15 s, about 2 s after an edit and on **Sync Now**, and work even when the computers are on different networks. The **Synced devices** list shows when each one last synced.

## Pairing over Wi‑Fi (optional)

1. Both computers must be on the same Wi‑Fi network.
2. On one computer, click **your name at the top of the sidebar → Pair a device**. It shows a code like `K7Q4-M9XP`, valid for 3 minutes.
3. On the other computer, click **your name → Join with code**. Pick the first computer from the list, or type the `IP:port` it shows, then enter the code.
4. After that, the two computers sync on launch, about 2 s after every edit, every 30 s, and whenever you press **Sync Now**.

The Windows firewall will ask whether to allow College Pomodoro on private networks. Allow it, because sync uses TCP port 47821 and mDNS. On the Mac, allow "Local Network" access when macOS asks.

## Building

### Windows (on the Windows PC)

1. Install Rust from https://rustup.rs (choose the default MSVC toolchain; it installs the Visual Studio Build Tools if needed).
2. In this repository's `windows` folder:

```bash
cargo test --lib
```

```bash
cargo run --release
```

The executable is `windows\target\release\college-pomodoro.exe`. Copy it anywhere. It keeps its data in `%APPDATA%\College Pomodoro`.

The installer (`CollegePomodoro-Setup-x64.exe`) is built from `windows\installer\college-pomodoro.iss` with Inno Setup 6 by the release workflow. It installs per user into `%LOCALAPPDATA%\Programs\College Pomodoro` with a Start menu entry and an uninstaller, and never touches the data folder.

### macOS

```bash
cd macos && ./scripts/make-app.sh
```

This produces `macos/dist/College Pomodoro.app`, a universal (Apple Silicon and Intel) build with an ad-hoc signature. Run `swift test` for the core tests.

### Headless sync test tools

`windows/target/*/cpomo-cli` and `macos/.build/*/cpomo-mac-cli` can host, join, add, list, and sync against any database. They were used to verify Mac ⇄ Windows pairing and sync end to end. Set `CPOMO_DATA_DIR` to point either app at a separate data folder for testing.

## Notes and limits

- Custom backgrounds stay on the computer where you add them. Built-in scenes and every other setting sync.
- Sync is local network only. Devices catch up the next time they see each other.
- Updates: **Settings → About → Check update** asks GitHub for the latest release; **Update & restart** downloads it, checks it against `SHA256SUMS.txt`, replaces the app and reopens it. Your data folder is kept. The apps also check quietly at launch.

## Releasing a new version

1. Add a `## <version>` section to `docs/CHANGELOG.md`.
2. Run `scripts/release.sh <version>` (for example `scripts/release.sh 1.0.1`).
3. GitHub Actions (`.github/workflows/release.yml`) builds and tests both apps and publishes the release. Each app's Check update button then offers it.
- The "Group" toggle exists in Settings but has no feature behind it yet (the spec doesn't define one).
