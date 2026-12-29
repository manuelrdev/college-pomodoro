<div align="center">

<img src="docs/images/icon.png" width="128" alt="College Pomodoro icon">

# College Pomodoro

**Plan your semester. Focus in short sessions. Never miss a deadline.**

A free study planner and Pomodoro timer for **Mac**, **Windows** and **Linux**: your classes, tests, topics and notes in one planner, a calm focus timer with living nature backgrounds and brown noise, a 3D garden that grows when you finish a Pomodoro, and sync between your computers.

[![Latest release](https://img.shields.io/github/v/release/manuelrdev/college-pomodoro?label=latest&color=5B9EA0)](https://github.com/manuelrdev/college-pomodoro/releases/latest)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-555?logo=apple)
![Windows 10/11](https://img.shields.io/badge/Windows-10%20%7C%2011-555?logo=windows)
![Linux](https://img.shields.io/badge/Linux-64--bit-555?logo=linux&logoColor=white)

### [⬇ Download for Mac](https://github.com/manuelrdev/college-pomodoro/releases/latest/download/CollegePomodoro-macos.dmg) &nbsp;·&nbsp; [⬇ Download for Windows](https://github.com/manuelrdev/college-pomodoro/releases/latest/download/CollegePomodoro-Setup-x64.exe) &nbsp;·&nbsp; [⬇ Linux (.deb)](https://github.com/manuelrdev/college-pomodoro/releases/latest/download/CollegePomodoro-linux-x64.deb) or [.tar.gz](https://github.com/manuelrdev/college-pomodoro/releases/latest/download/CollegePomodoro-linux-x64.tar.gz)

<img src="docs/images/mac-focus.jpg" alt="The focus timer on a Mac: a large clock in a thin ring over leaves and soft light, the planner in the sidebar and today's focus stats on the right" width="900">

</div>

---

## Contents

- [Install](#install)
- [A quick tour](#a-quick-tour)
- [How to use it](#how-to-use-it)
- [Get the most out of it](#get-the-most-out-of-it)
- [Keyboard shortcuts](#keyboard-shortcuts)
- [Your data and privacy](#your-data-and-privacy)
- [Help and ideas](#help-and-ideas)

---

## Install

### Mac (macOS 14 or later, Apple Silicon and Intel)

1. Download **[CollegePomodoro-macos.dmg](https://github.com/manuelrdev/college-pomodoro/releases/latest/download/CollegePomodoro-macos.dmg)** and open it.
2. Drag **College Pomodoro** onto the **Applications** folder in the window that opens.
3. Open it from Applications or Launchpad. The app is free and not notarized by Apple, so the first time macOS may say it can't check it. Click **Done**, open **System Settings → Privacy & Security**, scroll down and click **Open Anyway**. (On older macOS you can right-click the app and choose **Open**.) You only do this once.
4. If macOS asks to allow **Local Network** access, allow it so Wi‑Fi sync with your other computer works.

### Windows (10 or 11, 64‑bit)

1. Download **[CollegePomodoro-Setup-x64.exe](https://github.com/manuelrdev/college-pomodoro/releases/latest/download/CollegePomodoro-Setup-x64.exe)** and run it. It installs for your account only, so no administrator password is needed, and adds a Start menu entry and an uninstaller.
2. If Windows shows **"Windows protected your PC"**, click **More info → Run anyway**. (The installer isn't signed with a paid certificate.)
3. When the firewall asks, allow College Pomodoro on **private networks** so Wi‑Fi sync works.

Prefer no installer? The [portable Windows app](https://github.com/manuelrdev/college-pomodoro/releases/latest/download/CollegePomodoro-windows-x64.exe) is a single `.exe` you can keep in any folder.

### Linux (64‑bit PC)

- **Ubuntu, Debian, Mint and the like:** download [CollegePomodoro-linux-x64.deb](https://github.com/manuelrdev/college-pomodoro/releases/latest/download/CollegePomodoro-linux-x64.deb) and open it with your software installer.
- **Any other distribution:** download [CollegePomodoro-linux-x64.tar.gz](https://github.com/manuelrdev/college-pomodoro/releases/latest/download/CollegePomodoro-linux-x64.tar.gz), unpack it and run `./install.sh`. It installs for your account only and adds the app to your applications menu; `./install.sh --remove` takes it away.

Works on Wayland and X11. There is no system tray timer on Linux, and iCloud Drive isn't available there: sync over Wi‑Fi or with a folder a Google Drive client keeps in sync. Installed with the `.deb`? Update by installing the new one.

### Updating

Open **Settings → About → Check update**, then **Update & restart**. The app downloads the new version, checks it against the published checksums, replaces itself and reopens. Your tasks and settings stay. It also checks quietly every time it starts.

---

## A quick tour

### A planner that knows your classes

Open the app and see the day: classes with their times and rooms, work that's due, topics to review, and how many days are left until each test. **Study next** picks the topics that matter most, with your nearest test first. Drag one onto a day to plan it, and see your week as cards or by the hour.

<img src="docs/images/mac-planner.jpg" alt="The planner: today's classes and work, tests ahead with their progress, and what to study next" width="900">

<img src="docs/images/mac-week.jpg" alt="The week as a timeline: classes, work shifts, a test and what is planned for each day" width="900">

### Draw your schedule

Drag down a day to mark when a class or a work shift starts and ends, then name it. Move a block to another day, stretch it, give it a color. Your week then shows up on the planner every day.

<img src="docs/images/mac-schedule.jpg" alt="The schedule maker: a week by the hour with classes and work in color" width="900">

### Every class in one place

Each class has its own page with four tabs: **Work**, **Tests**, **Topics** and **Notes**. The dots next to a topic show how well you know it. Study it and it moves up a stage, then comes back for review after 2, 5 and 12 days until it sticks.

<table>
<tr>
<td width="50%"><img src="docs/images/mac-topics.jpg" alt="The topics of a class, grouped by unit"><br><sub>The topics of a class, by unit</sub></td>
<td width="50%"><img src="docs/images/mac-notes.jpg" alt="Notes, with a list on the left and the open note on the right"><br><sub>Notes, linked to their class and topic</sub></td>
</tr>
<tr>
<td width="50%"><img src="docs/images/win-tests.jpg" alt="Tests of a class on Windows, with the topics each one covers"><br><sub>Tests and the topics they cover, on Windows</sub></td>
<td width="50%"><img src="docs/images/win-planner.jpg" alt="The planner on Windows, light theme"><br><sub>The planner on Windows</sub></td>
</tr>
</table>

### Your semester on one calendar

Every assignment, test and study week appears on a monthly calendar, color‑coded by class. Filter to **Tests**, **Week Study** or **Tasks**, add something to any day with `+`, and click an item to edit it or start focusing on it.

<img src="docs/images/mac-calendar.jpg" alt="Monthly calendar with color-coded class items" width="900">

### Today, lists and classes

The sidebar holds smart lists (**Today**, **Tomorrow**, **This Week**, **Planned**, **Someday**, **Events**, **Completed** and more) and your semesters as folders, each with its classes, the time left and the number of open items. Each list shows four numbers at the top: time planned, tasks left, time already focused and tasks completed.

<table>
<tr>
<td width="50%"><img src="docs/images/mac-today.jpg" alt="The Today list on Mac"><br><sub>Today on Mac</sub></td>
<td width="50%"><img src="docs/images/win-editor.jpg" alt="Editing a task on Windows, with subtasks"><br><sub>Editing a task with subtasks on Windows</sub></td>
</tr>
</table>

### A focus timer that stays out of the way

Pick a task or a topic and press **Start focus**. While a session runs, the sidebar, the buttons and the stats fade back; point at them and they return. The right-hand panel shows today's focus time, what's due today and a timeline of your sessions.

<table>
<tr>
<td width="50%"><img src="docs/images/win-focus.jpg" alt="Focus timer during a session, with everything but the clock faded back"><br><sub>A session running on Windows</sub></td>
<td width="50%"><img src="docs/images/mac-focusmode.jpg" alt="Focus mode: only the clock and the background"><br><sub>Focus mode: just the clock</sub></td>
</tr>
</table>

### Study Worlds: a garden that grows when you study

Let the timer reach zero and you earn a **mystery seed**. Plant it on one of five floating islands, water it, and wait to see what blooms. There are 40 real plants, from common to ultra rare: saguaro and prickly pear from Mexico, Himalayan poppies, tree ferns. Each opens a page about where it grows and what makes it special. Pick one as your **Focus Companion** and it sits beside your timer. Give up on a session and it wilts.

<table>
<tr>
<td width="50%"><img src="docs/images/mac-worlds.jpg" alt="An island of Study Worlds with its plants"><br><sub>Desert Land, one of five islands</sub></td>
<td width="50%"><img src="docs/images/mac-almanac.jpg" alt="The almanac page of a plant"><br><sub>Every plant is real and has its own page</sub></td>
</tr>
</table>

### Living nature, and brown noise

Fourteen nature scenes move gently behind the whole app, and its see-through panels let them show: leaves sway, water ripples, mist drifts, snow falls. They slow down while a session runs. There are also 16 still backgrounds (window light, paper and lines, soft gradients, plain colors), and you can add your own photo. All of them have a dark and a light version, and the app takes its colors from the one you choose.

The sound button at the top right plays **brown noise** from any screen. Rain, stream, ocean, forest, café and white noise are one click further.

<img src="docs/images/scenes.jpg" alt="The fourteen nature scenes, from a forest canopy and northern lights to a moonlit sea, desert stars and lavender fields" width="900">

### Turn a syllabus into a calendar in a minute

**Import** gives you a ready-made prompt for any AI chat (ChatGPT, Gemini, Claude, Copilot…). Attach your syllabus (a PDF, Word file, spreadsheet, photo, screenshot or copied text), paste the prompt, and import the answer: every exam, quiz and assignment lands on its due date, and each class gets its professor, room, meeting times and topics.

<table>
<tr>
<td width="50%"><img src="docs/images/win-import.jpg" alt="Import a syllabus in three steps"><br><sub>Import a syllabus</sub></td>
<td width="50%"><img src="docs/images/mac-profile.jpg" alt="Profile and Sync with iCloud Drive and Google Drive"><br><sub>Profile & Sync</sub></td>
</tr>
</table>

### Your computers, in sync

Use it on a Mac at home and a Windows PC on campus. Connect both to the same **iCloud Drive** or **Google Drive** folder and they stay in sync on any network, or pair them directly over Wi‑Fi with a code.

<table>
<tr>
<td width="50%"><img src="docs/images/mac-settings.jpg" alt="Settings: Appearance and the background picker"><br><sub>Settings → Appearance & Theme</sub></td>
<td width="50%"><img src="docs/images/win-onboard-0.jpg" alt="The welcome screen"><br><sub>The welcome screen on first launch</sub></td>
</tr>
</table>

---

## How to use it

### 1. First launch

A short introduction asks your name, whether you're in high school or college, your degree (optional) and a photo (optional). Already use the app on another computer? Choose **I already use College Pomodoro on another computer** to connect sync straight away.

### 2. Build your semester

The quickest way is **Build my schedule** on the planner: draw your classes and work on the week and save. You can also do it step by step:

1. Click **Folder** at the bottom of the sidebar to create a semester, for example *Fall 2026*.
2. Click **Class** to add each class: name, color, professor, room and when it meets. Its color follows it everywhere: planner, calendar, lists and stats.
3. Right‑click a class or folder to edit, rename or delete it. In **Settings → Projects** you can hide classes you've finished.
4. On the class's **Tests** tab, save each test date. On **Topics**, add what the class covers or click **Import topics** and paste a list, one topic per line. Then choose which topics each test covers.

### 3. Add what you need to do

- Use the **quick‑add bar** at the top of any list: type a title, choose the kind, how many Pomodoros you think it needs (the dots), the class and the due date, then press **Enter**.
- There are three kinds of items:
  - **Task**: homework, readings, labs, essays.
  - **Test**: quizzes, midterms and finals. They stand out on the calendar and have their own filter.
  - **Week Study**: a block of review that spans a whole week on the calendar.
- Click an item to open the editor: priority, start and due dates, notes, and **subtasks** (break a project into steps and tick them off).
- No date yet? Switch on **Someday** and it waits in the Someday list.

### 4. Import a syllabus (optional, but a huge time saver)

1. Click **Import** at the bottom of the sidebar, then **Copy AI prompt**. (The prompt is also in [`shared/syllabus-prompt.md`](shared/syllabus-prompt.md).)
2. In any AI chat, attach what you have (PDFs, Word files, slides, spreadsheets, photos, screenshots, handwritten notes, a picture of your weekly schedule or copied text), paste the prompt and send.
3. Save the answer as a `.json` file and choose it in **Import**, or paste it in. Exams, midterms, finals and quizzes become **Tests**; everything else becomes **Tasks**, each on its due date. Classes get their professor, room, meeting times and topics too. Importing the same file twice adds nothing.

### 5. Focus

1. Open **Focus Timer** (or press the ▶ next to any task, which starts it right away).
2. Choose what you're working on, a task or a topic, from the menu at the top of the timer.
3. Press **Start focus**. A Pomodoro is 25 minutes, then a 5‑minute break, and every 4th break is a 15‑minute long break. Change these in **Settings → Pomodoro Timer**.
4. Use the buttons under the timer to:
   - switch between **Pomodoro**, **Short Break**, **Long Break** and **Stopwatch**;
   - play background sound: **brown noise**, **rain**, **stream**, **ocean**, **forest**, **café** or **white noise**;
   - turn on **Focus Mode**: the side panels slide away and the clock grows. Move the mouse to show the controls, and press **Esc** to come back.
5. Finished early? **Complete** logs the time you actually focused. **Reset** throws the session away without logging it.

While the timer runs on another screen, a small timer floats at the bottom of the window. The timer is also in the Mac menu bar and the Windows system tray, so you can pause it without opening the app.

### 6. Watch your progress

- **Focused today** and the **Sessions today** timeline show what you've done today.
- Turn on **Settings → General → Time by Class** to see which classes got your time over the last 7 days. **Session Tally** adds a mark for every Pomodoro you finish today.
- The **Completed** list keeps everything you've finished.

### 7. Sync your computers

1. Install the same cloud service on both computers: **iCloud Drive** (built into the Mac; *iCloud for Windows* on the PC) or **Google Drive for desktop**.
2. On each computer, click **your name at the top of the sidebar** and press **Connect** on the same service. If the app can't find the folder, it asks you to choose it.
3. That's it. They sync on launch, every 15 seconds, a couple of seconds after each change, and whenever you press **Sync Now**, even on different networks.

**Same Wi‑Fi instead?** Open **your name → Local Wi‑Fi Sync → Pair a device** on one computer. It shows a code like `K7Q4-M9XP` (valid for 3 minutes). On the other computer, choose **Join with code**, pick the first computer and type the code.

Custom photo backgrounds stay on the computer where you added them. Everything else syncs.

### 8. Back up

**Profile & Sync → Export Backup** (or **Settings → About**) saves everything (semesters, classes, tasks, topics, notes, focus records and settings) as one JSON file.

---

## Get the most out of it

- **Import every syllabus in week one.** Ten minutes at the start of the semester means no surprise deadlines later. Check the calendar after importing and fix anything the AI misread.
- **Estimate in Pomodoros, not hours.** "3 Pomodoros" is easier to start than "an hour and a half". The numbers at the top of each list then add up your real workload for the day and the week.
- **Plan on Sunday.** Open **This Week**, make sure every item has a due date, and add a **Week Study** block for each test coming up in the next two weeks.
- **Break big work into subtasks.** A project with five small steps gets done; a project with one big title gets postponed.
- **Pick the task before you press Start.** Focus time is then counted for that task and its class, and **Time by Class** shows honestly where your time went.
- **Take the breaks.** They're part of the method: stand up, drink water, look away from the screen. If you lose track, switch on **Auto Start of Break** in Settings → Pomodoro Timer.
- **Use Focus Mode for deep work.** Focus Mode plus rain or brown noise hides everything else on the screen.
- **Use Someday as an inbox.** Ideas and "one day" tasks go there instead of cluttering Today.
- **Pick one background and keep it.** A familiar screen is easier to ignore. If you like variety, turn on **Change background every new session**.
- **Tie topics to tests.** Once a test knows its topics, the planner can tell you what to study next and how far along you are.
- **Check Time by Class on Fridays.** If a class you're worried about is at the bottom, that's your plan for next week.

---

## Keyboard shortcuts

| Action | Mac | Windows |
| --- | --- | --- |
| Start / pause the timer | `⌘ ↩` | `Ctrl + Enter` |
| Complete the session | `⇧ ⌘ ↩` | `Ctrl + Shift + Enter` |
| Reset the timer | `⌥ ⌘ R` | — |
| Planner / Calendar / Focus Timer / Notes / Today | `⌘ 1` to `⌘ 5` | `Ctrl + 1` to `5` |
| Background sound on / off | `⇧ ⌘ B` | `Ctrl + Shift + B` |
| Sync now | `⇧ ⌘ S` | `Ctrl + Shift + S` |
| Settings | `⌘ ,` | `Ctrl + ,` |
| Check for updates | Go menu | `Ctrl + U` |
| Leave Focus Mode | `Esc` | `Esc` |
| Full-screen window | green window button | `F11` |

---

## Your data and privacy

- No account, no sign‑up, no ads, no tracking.
- Your data lives on your computer: `~/Library/Application Support/College Pomodoro/` on a Mac, `%APPDATA%\College Pomodoro\` on Windows, `~/.local/share/College Pomodoro/` on Linux.
- Cloud sync only uses a folder in **your own** iCloud Drive or Google Drive. Wi‑Fi sync is end‑to‑end encrypted between your paired computers.
- Updates come from this repository's GitHub releases and are checked against `SHA256SUMS.txt` before they're installed.

---

## Help and ideas

Found a problem, or want to suggest something? [Open an issue](https://github.com/manuelrdev/college-pomodoro/issues).

