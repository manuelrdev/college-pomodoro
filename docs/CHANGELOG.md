# Changelog

## 1.9.2
- Much lighter on your computer: the animated background now uses about a third of the CPU it did while the timer runs on Mac, and stops completely when the timer is paused, the window is minimized, hidden or covered (it picks up again the moment you can see it).
- Windows: the app no longer uses CPU while sitting idle.
- The background picker draws its thumbnails in the background and frees them when you close it; custom photos and your profile picture take far less memory.
- More reliable sync: a long Wi-Fi sync is no longer cut off partway, a device on another network is retried calmly instead of constantly, cloud sync files are written in one safe step, and incoming changes are saved together.
- Windows: the timer counts down by the clock, so it stays exact through sleep and wake.

## 1.9.1
- Windows: the task selector at the top of the Focus screen is one clean rounded pill with its own scrolling menu, matching the Pomodoro mode button (no more box inside the pill).

## 1.9.0
- Smooth 60 fps backgrounds on both Mac and Windows, drawn at your screen's full resolution (no more soft, stretched backgrounds on Windows).
- Pausing no longer freezes the scene: everything glides back to its calm resting pose over a couple of seconds, and starting again eases the motion back in.
- More of each scene moves: pine trees sway, mist bands drift to and fro, moons orbit and Saturn's ring tilts, coral sways, jellyfish pulse, cherry petals tumble, fireflies wander and blink, city windows flicker, the UFO's lights chase round, the retro sun's stripes scroll, and pulses run along every circuit trace.
- Pixel-art scenes stay razor-sharp at any window size.
- Windows: the search bar and the sidebar items line up on both edges with a proper gap between them, and the Pomodoro mode button on the Focus screen is one clean rounded pill with its own menu.

## 1.8.1
- Windows: updates no longer fail with "Download failed … (os error 10060)" on slower connections. The download has no time limit as long as data keeps arriving, retries up to 3 times continuing where it stopped, and shows its progress (MB and %) in Settings → About.

## 1.8.0
- Animated backgrounds: when you start a focus session the background comes alive and eases back to still when you pause. Every scene moves in its own way: twinkling stars and shooting stars, drifting mist and nebulae, shimmering water, waving aurora, rain, snow, falling petals, rising lanterns and embers, fireflies, swimming fish and bubbles, a passing train, the lighthouse beam sweeping, flickering campfire, bobbing jellyfish, swaying bamboo, pulses running along circuit traces, the oscilloscope scan, a hovering UFO and spinning pixel coins. Your own photo backgrounds get softly rising light motes.
- Fullscreen on the Focus screen no longer takes over the whole screen: it hides the side panels and controls and makes the clock bigger inside the window. Move the mouse to show Pause/Resume and Exit Fullscreen; press Esc to leave.
- Profile & Sync now always takes its colours from the current background.

## 1.7.0
- 20 new timer backgrounds, and the background picker is now split into categories:
  - Cozy & Atmospheric: Aurora Borealis, Sakura Twilight, Rainy Window, Firefly Meadow, Winter Cabin, Lighthouse Cove.
  - Japanese & Lo-Fi: Kyoto Pagoda, Torii at Dusk, Bamboo Mist, Midnight Tokyo.
  - Cosmic & Sci-Fi: Saturn Rings, Solar Eclipse, Nebula Drift, Lunar Base (plus the earlier space scenes).
  - Engineering & Retro: PCB Midnight, Oscilloscope Glow, Starlight Train, Campfire Pines, Coral Reef Night, Pixel Rain (plus Retro Arcade and the pixel scenes).
  - Nature & Landscapes: the original mountain, lake and sky scenes. Your own backgrounds sit under "Your Backgrounds".
- Background names in the picker have a soft shade so they read on light scenes.

## 1.6.1
- Focus screen: the status panel stays against the right edge of the window with Floating Panels on (it drifted to the middle on large windows), and it now grows and shrinks with the window.

## 1.6.0
- Floating Panels (Settings → Appearance → Layout): one continuous background behind the whole window, a floating frosted-glass sidebar and, on the Focus screen, every status card ("Focus Time of Today", "Today", records, ranking, forest) as its own floating glass card. Off brings back the classic docked sidebars with dividers.
- 12 new timer backgrounds: Deep Space, The Sun, Full Moon, Jupiter, Meteor Shower, Alien Visit, Under the Ocean, Retro Arcade, Pixel Quest, Pixel Mountains, Sunrise and Sunset.
- Cloud Sync that works on any network: connect iCloud Drive or Google Drive in Profile & Sync on both computers and they keep each other up to date through that folder, even on different Wi‑Fi. Local Wi‑Fi pairing is still there as an option.
- Redesigned Profile & Sync: a compact frosted window with your profile card (photo button, name, High School / College, degree), the Cloud Sync card with live status, Sync Now, the synced devices list, and Export Backup / Delete Data at the bottom.

## 1.5.4
- Floating sidebar is now a true frosted-glass card: no column or divider line behind it, the wallpaper runs continuously and shows in an even 10pt gap around the card.
- The card is translucent midnight-navy glass (with a strong blur on Mac), 16pt rounded corners, a crisp 1px edge all the way round, a faint top highlight and a soft shadow that lifts it off the background.
- Mac: the window buttons sit inside the card's top-left corner with more room around them.

## 1.5.3
- Mac: the floating sidebar runs the full height of the window again, with the close, minimize and zoom buttons tucked inside its top corner.
- Windows: right-click a course for Move to Folder, Rename, Color, Hide Course and Delete Course and Its Items; right-click a folder to rename or delete it.
- Windows: the add-task row and the sort control no longer show boxes. Task type, course, date and sort are plain text with a small arrow that opens a clean menu, like on the Mac.

## 1.5.2
- Mac: fixed the right-click menu on a course flickering so Color and Move to Folder could not be opened. The timer clock no longer redraws the whole window four times a second, which also makes the app lighter.
- Course colors: five colors to pick from (Teal, Pink, Blue, Orange, Purple, no hex codes) and a "+" for any color. On Mac "+" opens the macOS color picker; on Windows it shows color strips you click. Used when creating a course, from the course's right-click menu (Mac) and from the color dot in Settings → Projects.

## 1.5.1
- Windows: the Course, Import and Folder buttons now share the sidebar width evenly, so Folder no longer spills onto the page.
- Windows: with the floating sidebar, your name and photo now sit inside the panel.
- Mac: with the floating sidebar, the panel starts below the close, minimize and zoom buttons so they no longer cover it.
- Mac: double-clicking the top of the window now makes it fill the screen (and back to its previous size on the next double-click) instead of entering full-screen mode.

## 1.5.0
- Windows installer: download CollegePomodoro-Setup-x64.exe from the downloads page. It installs for your account (no admin password), adds College Pomodoro to the Start menu, can add a desktop shortcut, and appears in Settings → Apps for uninstalling. Your study data is kept. Check update keeps working inside the installed app.
- Floating sidebar: turn it on in Settings → Appearance → Sidebar. The sidebar becomes a separate rounded glass panel with a darker tint, a soft blur (Mac), a thin edge and a shadow. Turn it off to keep the edge-to-edge sidebar.
- Calendar: clicking a week or item now opens its course with that item expanded, so you see and tick its steps there. The calendar no longer pops up long lists.
- Mac: the Edit study item window no longer breaks with many steps; the steps scroll inside their own box.
- Windows: the search box no longer shows a second box inside it, and the Course button always works (with no folder yet, it asks you to create one first).

## 1.4.1
- Deleting a course now deletes its items too, so nothing is left behind on the calendar. Deleting a folder removes its courses and their items.
- Cleans up once after updating: items left behind by courses deleted in earlier versions are removed. Items you changed after that are kept.
- Calendar: week bars no longer spill into the next week when the window is small. Bars that don't fit are counted in "+N more" next to the day number; on Mac, click it to see them.
- Mac: double-click the top of the window to enter or leave full screen.

## 1.4.0
- Study steps: the AI prompt now looks for daily steps in your syllabus or planner. Each week becomes one Week Study item with a checklist underneath, so you can follow it step by step.
- Click a week (or any item with steps) to open its checklist and tick steps off. The pencil opens the editor, where you can add, rename or remove steps.
- Calendar: study weeks are now one bar that runs from the first day to the last, across every day they cover, and carry on into the next row.
- Items can have a start date; anything with a start and due date shows as a bar.
- Drag a course onto another semester folder to move it. On Mac you can also right-click a course and choose Move to Folder.
- Importing an updated syllabus file adds new steps and start dates to items you already have, without duplicating them.

## 1.3.0
- Syllabus import: copy the AI prompt (Import at the bottom of the sidebar), give it your syllabus PDF in any AI chat, then import the JSON it returns. Every assignment, exam and quiz lands on the calendar. Importing the same file twice adds nothing.
- New start screen: an introduction, then About you, then Add your courses. You can also choose "I already use College Pomodoro on another computer" to pair and copy everything over.
- The sidebar and the timer's side panel are now a darker see-through tint with a soft edge, so the scene stays visible.

## 1.2.0
- The timer's scene now shows through the whole app: the sidebar, lists, calendar and status panel are tinted glass over it.
- Mac: much thinner top bar. The Settings gear now sits in the same row as the window buttons.
- Smoother fades when switching screens and when the theme changes.

## 1.1.0
- New welcome screen on first launch: your name, high school or college student, degree name and an optional photo.
- Your name and photo now sit at the top of the sidebar. Click them for your profile, account and pairing with your other computer.
- The Settings gear on the right keeps all the other app settings.
- The app now opens on the Calendar.
- Mac: fixed the Focus Timer screen blocking clicks on the sidebar.
- Windows: fixed the calendar squeezing all days into one column.

## 1.0.2
- Mac: "Update & restart" now always restarts, even while Settings is open.

## 1.0.1
- Version bump only (the Mac restart fix was left out by mistake; it ships in 1.0.2).

## 1.0.0
- First release: SwiftUI app for macOS and Rust/Slint app for Windows.
- Semesters, courses, Today/Calendar views, Pomodoro focus timer with rotating backgrounds and M3 dynamic colour.
- Wi‑Fi pairing with a code and encrypted sync between the Mac and the Windows PC.
- Settings → About → Check update installs new versions from GitHub releases.
