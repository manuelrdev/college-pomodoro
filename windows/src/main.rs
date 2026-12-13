// College Pomodoro for Windows: Rust + Slint front end over pomodoro_core.
#![cfg_attr(all(windows, not(debug_assertions)), windows_subsystem = "windows")]

slint::include_modules!();

use base64::Engine;
use chrono::{Datelike, Local, NaiveDate, Timelike};
use pomodoro_core::audio::{Audio, ALARMS, NOISES};
use pomodoro_core::model::*;
use pomodoro_core::scenes;
use pomodoro_core::store::{now_ms, Store};
use pomodoro_core::sync::{SyncEvent, SyncService};
use pomodoro_core::theme::{self, Rgb};
use pomodoro_core::views::{fmt_minutes, fmt_relative, Data, SMART_LISTS};
use slint::{Color, ComponentHandle, Image, ModelRc, Rgba8Pixel, SharedPixelBuffer, SharedString, VecModel};
use std::cell::RefCell;
use std::collections::HashMap;
use std::path::PathBuf;
use std::rc::Rc;
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant, SystemTime};

const COURSE_COLORS: [&str; 10] = ["#80CBC4", "#F48FB1", "#90CAF9", "#FFCC80", "#A5D6A7", "#CE93D8", "#EF9A9A", "#B0BEC5", "#FFF59D", "#80DEEA"];
const MODES: [&str; 4] = ["Pomodoro", "Short Break", "Long Break", "Stopwatch"];

fn data_dir() -> PathBuf {
    if let Ok(d) = std::env::var("CPOMO_DATA_DIR") {
        if !d.is_empty() {
            return PathBuf::from(d);
        }
    }
    let base = std::env::var_os("APPDATA").map(PathBuf::from).unwrap_or_else(|| {
        // Non-Windows development builds keep their data apart from the Mac app's.
        PathBuf::from(std::env::var_os("HOME").unwrap_or_default()).join(".college-pomodoro-dev")
    });
    base.join("College Pomodoro")
}

fn col(c: Rgb) -> Color {
    Color::from_rgb_u8(c.0, c.1, c.2)
}
fn hexcol(h: &str) -> Color {
    col(Rgb::from_hex(h).unwrap_or(Rgb(128, 128, 128)))
}
/// "#RRGGBB" for a colour picked in the UI.
fn color_hex(c: Color) -> String {
    format!("#{:02X}{:02X}{:02X}", c.red(), c.green(), c.blue())
}
fn ss(s: impl AsRef<str>) -> SharedString {
    SharedString::from(s.as_ref())
}
fn model<T: Clone + 'static>(v: Vec<T>) -> ModelRc<T> {
    ModelRc::new(VecModel::from(v))
}
fn strings(v: impl IntoIterator<Item = String>) -> ModelRc<SharedString> {
    model(v.into_iter().map(SharedString::from).collect())
}

fn palette(s: &theme::Scheme) -> Palette {
    Palette {
        dark: s.dark,
        primary: col(s.primary),
        on_primary: col(s.on_primary),
        primary_container: col(s.primary_container),
        on_primary_container: col(s.on_primary_container),
        secondary_container: col(s.secondary_container),
        on_secondary_container: col(s.on_secondary_container),
        tertiary: col(s.tertiary),
        background: col(s.background),
        on_surface: col(s.on_surface),
        on_surface_variant: col(s.on_surface_variant),
        outline: col(s.outline),
        outline_variant: col(s.outline_variant),
        surface_lowest: col(s.surface_container_lowest),
        surface_low: col(s.surface_container_low),
        surface: col(s.surface_container),
        surface_high: col(s.surface_container_high),
        surface_highest: col(s.surface_container_highest),
        error: col(s.error),
    }
}

fn rgba_image(rgba: &[u8], w: u32, h: u32) -> Image {
    Image::from_rgba8(SharedPixelBuffer::<Rgba8Pixel>::clone_from_slice(rgba, w, h))
}

struct CustomBg {
    id: String,
    path: PathBuf,
    seed: Rgb,
}

#[derive(Default)]
struct TimerState {
    mode: usize, // index into MODES
    status: i32, // 0 idle, 1 running, 2 paused
    remaining: i64,
    elapsed: i64,
    /// Wall-clock end of the countdown (remaining = end - now), so sleep, wake and slow ticks never drift it.
    end: Option<SystemTime>,
    segment_start: Option<SystemTime>,
    focused: i64,
    session_start_ms: i64,
    cycle: i64,
    active_task: Option<String>,
}

/// Backdrop animation (see `App::animate`).
struct Anim {
    a: scenes::Anim,
    last: Option<std::time::Instant>,
    scene_id: Option<String>,
    scene: Option<&'static scenes::Scene>,
    /// Background id and physical size the back layer was drawn for.
    back_key: (String, u32, u32),
    back_gen: u64,
    back_busy: bool,
    busy: bool,
    /// The rest pose has been drawn: nothing to do until the timer starts or the window changes.
    idle: bool,
    /// Resolution factor for the front layer, lowered automatically if frames take too long.
    quality: f64,
    /// How many strips a frame is split into: as few as still draw it in time (each strip costs CPU).
    strips: usize,
    frames_since_probe: u32,
    last_start: Option<std::time::Instant>,
    /// The frame on screen, and the one before it (handed back to the renderer to draw into again,
    /// so frames don't allocate a new full-window buffer each time).
    shown: Option<SharedPixelBuffer<Rgba8Pixel>>,
    spare: Option<SharedPixelBuffer<Rgba8Pixel>>,
    /// The one long-lived thread that draws frames (none are started per frame).
    worker: Option<std::sync::mpsc::Sender<FrameJob>>,
}

struct FrameJob {
    scene: Option<&'static scenes::Scene>,
    a: scenes::Anim,
    w: u32,
    h: u32,
    buf: Option<SharedPixelBuffer<Rgba8Pixel>>,
    at_rest: bool,
    strips: usize,
}

impl Default for Anim {
    fn default() -> Self {
        Anim { a: scenes::Anim::default(), last: None, scene_id: None, scene: None, back_key: (String::new(), 0, 0),
            back_gen: 0, back_busy: false, busy: false, idle: false, quality: 1.0, strips: scenes::strip_range().1, frames_since_probe: 0, last_start: None,
            shown: None, spare: None, worker: None }
    }
}

thread_local! {
    /// Drives the backdrop at up to 60 fps; stopped whenever there is nothing to draw.
    static ANIM_TIMER: slint::Timer = slint::Timer::default();
    /// The window is fully covered by other windows (reported by the windowing system).
    static OCCLUDED: std::cell::Cell<bool> = const { std::cell::Cell::new(false) };
}

/// Starts the backdrop loop if it is stopped (cheap to call often).
fn wake_anim() {
    ANIM_TIMER.with(|t| {
        if !t.running() {
            t.start(slint::TimerMode::Repeated, Duration::from_millis(16), || with_app(|a| a.animate()));
        }
    });
}

fn stop_anim() {
    ANIM_TIMER.with(|t| t.stop());
}

/// The frame worker: draws each requested frame into a recycled buffer (all cores), then hands it to
/// the UI thread and, unless that was the rest pose, asks for the next frame straight away.
fn spawn_frame_worker() -> std::sync::mpsc::Sender<FrameJob> {
    let (tx, rx) = std::sync::mpsc::channel::<FrameJob>();
    std::thread::Builder::new()
        .name("backdrop".into())
        .spawn(move || {
            for job in rx {
                let start = std::time::Instant::now();
                let mut buf = match job.buf {
                    Some(b) if b.width() == job.w && b.height() == job.h => b,
                    _ => SharedPixelBuffer::<Rgba8Pixel>::new(job.w, job.h),
                };
                // If the UI still holds this buffer, this copies it first (never draws over a frame on screen).
                scenes::render_front_into(job.scene, job.a, buf.make_mut_bytes(), job.w, job.h, job.strips);
                let ms = start.elapsed().as_secs_f64() * 1000.0;
                let at_rest = job.at_rest;
                let _ = slint::invoke_from_event_loop(move || with_app(|app| app.frame_done(buf, ms, at_rest)));
            }
        })
        .expect("backdrop thread");
    tx
}

fn premultiplied_image(buf: SharedPixelBuffer<Rgba8Pixel>) -> Image {
    Image::from_rgba8_premultiplied(buf)
}

struct App {
    ui: slint::Weak<AppWindow>,
    store: Arc<Mutex<Store>>,
    sync: Arc<SyncService>,
    cloud: Arc<pomodoro_core::cloud::CloudSync>,
    cloud_error: String,
    audio: Audio,
    data: Data,
    view: String,
    search: String,
    sort: i32,
    month: NaiveDate,
    cal_filter: i32,
    cal_add_day: String,
    editing: Option<String>,
    /// Where the last popup menu opened (a submenu reopens there) and what "Rename" applies to.
    menu_pos: (f32, f32),
    qa_course_map: Vec<usize>,
    rename_target: Option<(i32, String)>,
    /// Steps being edited in the editor dialog (saved with Save).
    ed_subs: Vec<Subtask>,
    /// Task rows showing their subtask checklist.
    expanded: std::collections::HashSet<String>,
    /// (kind, key) of each sidebar row, to resolve where a dragged course was dropped.
    nav_meta: Vec<(i32, String)>,
    timer: TimerState,
    custom: Vec<CustomBg>,
    anim: Anim,
    /// Background picker thumbnails by id (only while the picker is open).
    images: HashMap<String, Image>,
    thumbs_pending: bool,
    thumbs_gen: u64,
    /// The custom photo background on screen.
    photo_cache: Option<(String, Image)>,
    /// The profile photo, decoded once per change (keyed by a hash of its stored text).
    avatar_cache: Option<(u64, Image)>,
    course_ids: Vec<Option<String>>,
    focus_ids: Vec<Option<String>>,
    selected_found: Option<String>,
    joining: bool,
    join_error: String,
    banner_until: Option<Instant>,
    system_dark: bool,
    pair_open: bool,
    update: Option<pomodoro_core::updater::Release>,
    /// Keeps the start screen up for its later steps, after the name is already saved.
    onboarding_active: bool,
}

impl App {
    fn ui(&self) -> AppWindow {
        self.ui.upgrade().expect("window alive")
    }

    fn reload(&mut self) {
        let old = self.data.settings.clone();
        self.data = Data::load(&self.store.lock().unwrap());
        let s = &self.data.settings;
        if self.timer.status == 0 && (old.pomodoro_minutes != s.pomodoro_minutes || old.short_break_minutes != s.short_break_minutes || old.long_break_minutes != s.long_break_minutes) {
            self.timer.remaining = self.planned(self.timer.mode);
        }
        if self.timer.status == 1 && (old.white_noise != s.white_noise || old.white_noise_volume != s.white_noise_volume) {
            self.apply_noise();
        }
    }

    fn after_write(&mut self) {
        self.reload();
        self.sync.mark_dirty();
        self.cloud.mark_dirty();
        self.refresh();
    }

    fn import_syllabus(&mut self, text: &str) {
        let r = pomodoro_core::syllabus::parse(text).and_then(|v| pomodoro_core::syllabus::import(&self.store.lock().unwrap(), &v));
        let ui = self.ui();
        match r {
            Ok(sum) => {
                ui.set_import_result(ss(sum.message()));
                ui.set_import_error(ss(""));
                self.after_write();
            }
            Err(e) => {
                ui.set_import_error(ss(e));
                ui.set_import_result(ss(""));
            }
        }
    }

    fn put<T: serde::Serialize>(&self, table: &str, id: &str, v: &T) {
        let _ = self.store.lock().unwrap().put(table, id, serde_json::to_value(v).unwrap());
    }

    fn update_settings(&mut self, f: impl FnOnce(&mut serde_json::Value)) {
        let mut v = serde_json::to_value(&self.data.settings).unwrap();
        f(&mut v);
        let _ = self.store.lock().unwrap().put(SETTINGS, "settings", v);
        self.after_write();
    }

    fn banner(&mut self, text: &str) {
        self.ui().set_banner(ss(text));
        self.banner_until = Some(Instant::now() + Duration::from_secs(5));
    }

    // ---------------- theme ----------------
    fn is_dark(&self) -> bool {
        match self.data.settings.theme_mode.as_str() {
            "light" => false,
            "system" => self.system_dark,
            _ => true,
        }
    }

    fn background_id(&self) -> String {
        let id = &self.data.settings.selected_background_id;
        if scenes::scenes().iter().any(|s| &s.id == id) || self.custom.iter().any(|c| &c.id == id) {
            id.clone()
        } else {
            "misty_lake".into()
        }
    }

    fn bg_seed(&self, id: &str) -> Rgb {
        if let Some(c) = self.custom.iter().find(|c| c.id == id) {
            return c.seed;
        }
        scenes::scenes().iter().find(|s| s.id == id).and_then(|s| Rgb::from_hex(&s.seed)).unwrap_or(Rgb(110, 152, 163))
    }

    fn preset_seed(&self) -> Option<Rgb> {
        scenes::presets().into_iter().find(|p| p.id == self.data.settings.color_source).and_then(|p| Rgb::from_hex(&p.seed))
    }

    fn apply_theme(&self) {
        let ui = self.ui();
        let dark = self.is_dark();
        let timer_seed = self.preset_seed().unwrap_or_else(|| self.bg_seed(&self.background_id()));
        let app_seed = if self.data.settings.sync_theme_globally { timer_seed } else { self.preset_seed().unwrap_or(Rgb(0x5B, 0x9E, 0xA0)) };
        let t = ui.global::<Theme>();
        t.set_md(palette(&theme::scheme(app_seed, dark)));
        t.set_t(palette(&theme::scheme(timer_seed, dark)));
        // Profile & Sync always follows the current background (dark, so its text stays readable).
        t.set_sheet(palette(&theme::scheme(self.bg_seed(&self.background_id()), true)));
        ui.set_force_dark(dark);
    }

    /// One tick of the backdrop (every ~16 ms, and again as soon as a frame is shown). Drawn at the window's physical resolution: the back layer
    /// (sky, stars, sun) once per size, the front layer (mountains with swaying pines, mist, water, every
    /// moving part) every frame while animating. Both are drawn on worker threads, each frame split across
    /// all cores; while one is in flight, ticks are skipped, so a slow PC shows fewer frames rather than
    /// lagging. After a stop the motion eases back to the rest pose and the loop goes idle.
    fn animate(&mut self) {
        // Minimized, hidden in the tray or covered: draw nothing (the loop restarts when it shows again).
        let ui = self.ui();
        let win = ui.window();
        if win.is_minimized() || !win.is_visible() || OCCLUDED.with(|o| o.get()) {
            self.anim.last = None;
            stop_anim();
            return;
        }
        let now = std::time::Instant::now();
        let dt = self.anim.last.map(|l| now.duration_since(l).as_secs_f64()).unwrap_or(0.0);
        self.anim.last = Some(now);
        let running = self.timer.status == 1;
        self.anim.a.step(dt, running);
        let bg = self.background_id();
        let size = win.size();
        let (w, h) = (size.width.max(1), size.height.max(1));
        if self.anim.scene_id.as_deref() != Some(bg.as_str()) {
            self.anim.scene = scenes::scene(&bg);
            self.anim.scene_id = Some(bg.clone());
            self.anim.idle = false;
            self.ui().set_background_pixel(self.anim.scene.and_then(|s| s.pixel).unwrap_or(0) > 1);
        }
        // Back layer: redraw when the background or window size changed (one at a time).
        if (self.anim.back_key.0.as_str(), self.anim.back_key.1, self.anim.back_key.2) != (bg.as_str(), w, h) && !self.anim.back_busy {
            self.anim.back_key = (bg.clone(), w, h);
            self.anim.back_gen += 1;
            self.anim.idle = false;
            match self.anim.scene {
                Some(scene) => {
                    self.anim.back_busy = true;
                    let gen = self.anim.back_gen;
                    std::thread::spawn(move || {
                        let pm = scenes::render_back(scene, w, h);
                        let buf = SharedPixelBuffer::<Rgba8Pixel>::clone_from_slice(pm.data(), pm.width(), pm.height());
                        drop(pm);
                        let _ = slint::invoke_from_event_loop(move || with_app(|a| {
                            a.anim.back_busy = false;
                            if a.anim.back_gen == gen { a.ui().set_background_image(premultiplied_image(buf)); }
                            wake_anim();
                        }));
                    });
                }
                None => {
                    let img = self.photo(&bg);
                    self.ui().set_background_image(img);
                }
            }
        }
        if !running && self.anim.a.k == 0.0 && self.anim.idle {
            // At rest and already drawn: nothing moves, so stop the loop until something changes.
            self.anim.last = None;
            if !self.anim.back_busy { stop_anim(); }
            return;
        }
        // At most ~60 frames a second: smooth, without wasting the CPU.
        if self.anim.busy || self.anim.last_start.is_some_and(|l| now.duration_since(l).as_secs_f64() < 0.0155) {
            return;
        }
        let worker = self.anim.worker.get_or_insert_with(spawn_frame_worker).clone();
        let at_rest = !running && self.anim.a.k == 0.0;
        // Quality in steps of 1/8, so the frame size (and its buffer) only changes when a step changes.
        let q = if at_rest { 1.0 } else { ((self.anim.quality * 8.0).round() / 8.0).clamp(0.5, 1.0) };
        let (fw, fh) = (((w as f64 * q) as u32).max(1), ((h as f64 * q) as u32).max(1));
        let (fw, fh) = match self.anim.scene { Some(s) => scenes::draw_size(Some(s), fw, fh), None => (fw, fh) };
        let job = FrameJob { scene: self.anim.scene, a: self.anim.a, w: fw, h: fh, buf: self.anim.spare.take(), at_rest, strips: self.anim.strips };
        if worker.send(job).is_ok() {
            self.anim.last_start = Some(now);
            self.anim.busy = true;
        } else {
            self.anim.worker = None;
        }
    }

    /// Cheap check from the 4 Hz tick: does the stopped backdrop loop have work again?
    fn check_anim(&mut self) {
        let ui = self.ui();
        let win = ui.window();
        if win.is_minimized() || !win.is_visible() || OCCLUDED.with(|o| o.get()) { return; }
        let size = win.size();
        let changed = self.anim.back_key != (self.background_id(), size.width.max(1), size.height.max(1))
            || self.anim.scene_id.as_deref() != Some(self.background_id().as_str());
        if self.timer.status == 1 || self.anim.a.k > 0.0 || !self.anim.idle || changed { wake_anim(); }
    }

    /// A frame from the worker is ready: show it and keep the previous one for reuse.
    fn frame_done(&mut self, buf: SharedPixelBuffer<Rgba8Pixel>, ms: f64, at_rest: bool) {
        self.ui().set_background_moving(premultiplied_image(buf.clone()));
        self.anim.spare = self.anim.shown.replace(buf);
        self.anim.busy = false;
        if at_rest { self.anim.idle = true; }
        // Keep ~60 fps for the least CPU: a frame drawn in 9–14 ms is on time. Faster than that, use fewer
        // strips (less total work), then full sharpness; slower, more strips first, and only then a
        // slightly smaller front layer.
        let (fewest, most) = scenes::strip_range();
        self.anim.frames_since_probe += 1;
        if ms > 14.0 && self.anim.strips < most {
            self.anim.strips = (self.anim.strips + 2).min(most);
            self.anim.frames_since_probe = 0;
        } else if ms > 20.0 {
            self.anim.quality = (self.anim.quality * 0.92).max(0.5);
        } else if ms < 9.0 {
            if self.anim.quality < 1.0 { self.anim.quality = (self.anim.quality * 1.04).min(1.0); }
            else if self.anim.strips > fewest { self.anim.strips -= 1; }
        } else if self.anim.frames_since_probe >= 120 && self.anim.strips > fewest {
            // On time but not fast: every ~2 s try one strip fewer, so a busy moment that pushed the
            // count up does not keep it there.
            self.anim.strips -= 1;
            self.anim.frames_since_probe = 0;
        }
        // Start the next frame as soon as this one is shown (drawing runs back to back, not one per tick).
        if std::env::var_os("CPOMO_FPS_LOG").is_some() {
            thread_local! { static FPS: std::cell::Cell<(u32, f64, Option<Instant>)> = const { std::cell::Cell::new((0, 0.0, None)) }; }
            FPS.with(|f| {
                let (n, total, start) = f.get();
                let start = start.unwrap_or_else(Instant::now);
                let (n, total) = (n + 1, total + ms);
                let el = start.elapsed().as_secs_f64();
                if el >= 2.0 {
                    let sz = self.ui().window().size();
                    println!("fps {:.1}, draw {:.1} ms, quality {:.2}, strips {}, window {}x{}", n as f64 / el, total / n as f64, self.anim.quality, self.anim.strips, sz.width, sz.height);
                    f.set((0, 0.0, Some(Instant::now())));
                } else {
                    f.set((n, total, Some(start)));
                }
            });
        }
        if !at_rest { self.animate(); } else { wake_anim(); }
    }

    /// A custom photo background, decoded to at most 2560×1600 (never the full file), one at a time.
    fn photo(&mut self, id: &str) -> Image {
        if let Some((pid, img)) = &self.photo_cache {
            if pid == id { return img.clone(); }
        }
        let img = self.custom.iter().find(|c| c.id == id)
            .and_then(|c| image::open(&c.path).ok())
            .map(|i| { let i = i.thumbnail(2560, 1600).to_rgba8(); rgba_image(i.as_raw(), i.width(), i.height()) })
            .unwrap_or_default();
        self.photo_cache = Some((id.to_string(), img.clone()));
        img
    }

    /// A background picker thumbnail if it is ready. Missing ones are drawn together on worker threads
    /// (never on the UI thread); the gallery refreshes when they arrive. All are dropped when the picker closes.
    fn thumb(&mut self, id: &str) -> Image {
        if let Some(i) = self.images.get(id) {
            return i.clone();
        }
        if !self.thumbs_pending {
            self.thumbs_pending = true;
            let want: Vec<(String, Option<PathBuf>)> = scenes::scenes().iter().map(|s| (s.id.clone(), None))
                .chain(self.custom.iter().map(|c| (c.id.clone(), Some(c.path.clone()))))
                .filter(|(id, _)| !self.images.contains_key(id))
                .collect();
            let gen = self.thumbs_gen;
            std::thread::spawn(move || {
                // One after another: each thumbnail is itself drawn on all cores.
                let done: Vec<(String, SharedPixelBuffer<Rgba8Pixel>)> = want.into_iter().filter_map(|(id, path)| {
                    let rgba = match path {
                        Some(p) => image::open(p).ok()?.thumbnail(560, 320).to_rgba8(),
                        None => {
                            let pm = scenes::render(scenes::scene(&id)?, 280, 160);
                            image::RgbaImage::from_raw(280, 160, scenes::to_rgba(&pm))?
                        }
                    };
                    Some((id, SharedPixelBuffer::<Rgba8Pixel>::clone_from_slice(rgba.as_raw(), rgba.width(), rgba.height())))
                }).collect();
                let _ = slint::invoke_from_event_loop(move || with_app(|a| {
                    if a.thumbs_gen != gen { return; }
                    a.thumbs_pending = false;
                    for (id, buf) in done { a.images.insert(id, Image::from_rgba8(buf)); }
                    a.refresh_settings();
                }));
            });
        }
        Image::default()
    }

    /// The picker closed: let go of every thumbnail.
    fn release_thumbs(&mut self) {
        self.thumbs_gen += 1;
        self.thumbs_pending = false;
        if !self.images.is_empty() {
            self.images.clear();
            self.ui().set_scene_rows(model(vec![]));
        }
    }

    fn backgrounds_dir(&self) -> PathBuf {
        data_dir().join("Backgrounds")
    }

    fn load_custom(&mut self) {
        let mut v = vec![];
        if let Ok(rd) = std::fs::read_dir(self.backgrounds_dir()) {
            let mut paths: Vec<PathBuf> = rd.flatten().map(|e| e.path()).filter(|p| p.extension().map(|e| e == "jpg").unwrap_or(false)).collect();
            paths.sort();
            for p in paths {
                if let Ok(img) = image::open(&p) {
                    let small = img.thumbnail(96, 54).to_rgba8();
                    let seed = theme::extract_seed(small.as_raw(), Rgb(110, 152, 163));
                    let id = format!("custom:{}", p.file_stem().unwrap().to_string_lossy());
                    v.push(CustomBg { id, path: p, seed });
                }
            }
        }
        self.custom = v;
    }

    // ---------------- timer ----------------
    fn planned(&self, mode: usize) -> i64 {
        let s = &self.data.settings;
        match mode {
            0 => s.pomodoro_minutes * 60,
            1 => s.short_break_minutes * 60,
            2 => s.long_break_minutes * 60,
            _ => 0,
        }
    }

    fn display_seconds(&self) -> i64 {
        if self.timer.mode == 3 { self.timer.elapsed } else { self.timer.remaining }
    }

    fn progress(&self) -> f32 {
        if self.timer.mode == 3 {
            return (self.timer.elapsed % 3600) as f32 / 3600.0;
        }
        let total = self.planned(self.timer.mode).max(1);
        1.0 - self.timer.remaining as f32 / total as f32
    }

    fn apply_noise(&self) {
        let on = self.timer.status == 1 && (self.timer.mode == 0 || self.timer.mode == 3);
        self.audio.noise(if on { &self.data.settings.white_noise } else { "none" }, self.data.settings.white_noise_volume as f32);
    }

    fn rotate_background(&mut self) {
        let mut ids: Vec<String> = scenes::scenes().iter().map(|s| s.id.clone()).collect();
        ids.extend(self.custom.iter().map(|c| c.id.clone()));
        let cur = self.background_id();
        ids.retain(|i| *i != cur);
        if ids.is_empty() {
            return;
        }
        let pick = ids[(rand_index(ids.len())) % ids.len()].clone();
        self.update_settings(|v| v["selected_background_id"] = pick.into());
    }

    fn start(&mut self) {
        match self.timer.status {
            0 => {
                if self.timer.mode == 0 && self.data.settings.rotate_background_every_session {
                    self.rotate_background();
                }
                self.timer.session_start_ms = now_ms();
                self.timer.focused = 0;
                if self.timer.mode == 3 { self.timer.elapsed = 0 } else { self.timer.remaining = self.planned(self.timer.mode) }
            }
            1 => return,
            _ => {}
        }
        self.timer.segment_start = Some(SystemTime::now());
        if self.timer.mode != 3 {
            self.timer.end = Some(SystemTime::now() + Duration::from_secs(self.timer.remaining.max(0) as u64));
        }
        self.timer.status = 1;
        wake_anim();
        self.apply_noise();
        self.refresh();
    }

    fn accumulate(&mut self) {
        if let Some(s) = self.timer.segment_start.take() {
            self.timer.focused += s.elapsed().unwrap_or_default().as_secs_f64().round() as i64;
        }
    }

    fn pause(&mut self) {
        if self.timer.status != 1 {
            return;
        }
        self.accumulate();
        if let Some(e) = self.timer.end.take() {
            self.timer.remaining = e.duration_since(SystemTime::now()).unwrap_or_default().as_secs_f64().ceil() as i64;
        }
        self.timer.status = 2;
        self.audio.noise("none", 0.0);
        self.refresh();
    }

    fn complete(&mut self) {
        if self.timer.status == 0 {
            return;
        }
        if self.timer.status == 1 {
            self.accumulate();
        }
        self.finish(true);
    }

    fn reset(&mut self) {
        self.timer.status = 0;
        self.timer.end = None;
        self.timer.remaining = self.planned(self.timer.mode);
        self.timer.elapsed = 0;
        self.audio.noise("none", 0.0);
        self.refresh();
    }

    fn set_mode(&mut self, m: usize) {
        if self.timer.status != 0 {
            return;
        }
        self.timer.mode = m;
        self.timer.remaining = self.planned(m);
        self.timer.elapsed = 0;
        self.refresh();
    }

    fn focus_on(&mut self, id: &str, start: bool) {
        self.timer.active_task = Some(id.to_string());
        if start && self.timer.status == 0 {
            if self.timer.mode == 1 || self.timer.mode == 2 {
                self.timer.mode = 0;
            }
            self.start();
        } else {
            self.refresh();
        }
    }

    fn tick(&mut self) {
        if self.banner_until.map(|t| Instant::now() > t).unwrap_or(false) {
            self.banner_until = None;
            self.ui().set_banner(ss(""));
        }
        if self.timer.status == 1 {
            if self.timer.mode == 3 {
                self.timer.elapsed = self.timer.focused + self.timer.segment_start.map(|s| s.elapsed().unwrap_or_default().as_secs() as i64).unwrap_or(0);
            } else if let Some(e) = self.timer.end {
                self.timer.remaining = e.duration_since(SystemTime::now()).unwrap_or_default().as_secs_f64().ceil() as i64;
                if self.timer.remaining <= 0 {
                    self.accumulate();
                    self.finish(false);
                    return;
                }
            }
        }
        self.refresh_timer();
    }

    fn finish(&mut self, early: bool) {
        let mode = self.timer.mode;
        let planned = self.planned(mode);
        let duration = if early || mode == 3 { self.timer.focused } else { planned };
        let task = self.timer.active_task.as_ref().and_then(|id| self.data.task(id)).cloned();
        if duration >= 30 {
            let fs = FocusSession {
                id: String::new(),
                task_id: task.as_ref().map(|t| t.id.clone()),
                course_id: task.as_ref().and_then(|t| t.course_id.clone()),
                mode: match mode {
                    1 => SessionMode::ShortBreak,
                    2 => SessionMode::LongBreak,
                    _ => SessionMode::Pomodoro,
                },
                duration_seconds: duration,
                started_at: self.timer.session_start_ms,
                ended_at: now_ms(),
                background_id: self.background_id(),
            };
            self.put(FOCUS_SESSIONS, &uuid::Uuid::new_v4().to_string(), &fs);
        }
        if mode == 0 && (!early || duration >= planned / 2) {
            if let Some(mut t) = task.clone() {
                t.completed_pomodoros += 1;
                self.put(TASKS, &t.id.clone(), &t);
            }
        }
        self.timer.status = 0;
        self.timer.end = None;
        self.audio.noise("none", 0.0);
        let s = self.data.settings.clone();
        if s.alarm_sound != "none" {
            self.audio.chime(&s.alarm_sound, s.alarm_volume as f32);
        }
        let (next, auto) = match mode {
            0 => {
                self.timer.cycle += 1;
                notify("Pomodoro complete", &task.as_ref().map(|t| format!("{} — time for a break.", t.title)).unwrap_or("Time for a break.".into()));
                if s.disable_break {
                    (0, s.auto_start_next_pomodoro)
                } else if self.timer.cycle % s.long_break_after.max(1) == 0 {
                    (2, s.auto_start_break)
                } else {
                    (1, s.auto_start_break)
                }
            }
            1 | 2 => {
                notify("Break over", "Ready for the next focus session?");
                (0, s.auto_start_next_pomodoro)
            }
            _ => {
                notify("Focus logged", &format!("{} recorded.", fmt_minutes(duration / 60)));
                (3, false)
            }
        };
        self.timer.mode = next;
        self.timer.remaining = self.planned(next);
        self.timer.elapsed = 0;
        self.after_write();
        if auto {
            self.start();
        }
    }

    // ---------------- data actions ----------------
    fn add_task(&mut self, title: &str, kind: StudyType, pomos: i64, course: Option<String>, due: Option<String>, someday: bool, priority: Priority) {
        let title = title.trim();
        if title.is_empty() {
            return;
        }
        let orders = self.data.tasks.iter().map(|t| t.sort_order);
        let order = if self.data.settings.add_new_tasks_on_top { orders.min().unwrap_or(0) - 1 } else { orders.max().unwrap_or(0) + 1 };
        let t = Task { title: title.into(), kind, estimated_pomodoros: pomos.max(1), course_id: course, due_date: due, is_someday: someday, priority, sort_order: order, ..Default::default() };
        self.put(TASKS, &uuid::Uuid::new_v4().to_string(), &t);
        self.after_write();
    }

    fn toggle_task(&mut self, id: &str) {
        if let Some(mut t) = self.data.task(id).cloned() {
            t.is_completed = !t.is_completed;
            t.completed_at = t.is_completed.then(now_ms);
            if t.is_completed && self.data.settings.play_completion_sound {
                self.audio.chime("soft_chime", self.data.settings.alarm_volume as f32);
            }
            self.put(TASKS, id, &t);
            self.after_write();
        }
    }

    fn delete_course(&mut self, id: &str) {
        // A course's items go with it, so nothing is left behind on the calendar.
        for t in self.data.tasks.clone() {
            if t.course_id.as_deref() == Some(id) {
                let _ = self.store.lock().unwrap().delete(TASKS, &t.id);
                self.expanded.remove(&t.id);
            }
        }
        let _ = self.store.lock().unwrap().delete(COURSES, id);
        if self.view == format!("course:{id}") {
            self.view = "today".into();
        }
    }

    fn open_editor(&mut self, id: &str) {
        let Some(t) = self.data.task(id).cloned() else { return };
        self.editing = Some(id.into());
        let ui = self.ui();
        ui.set_ed_title(ss(&t.title));
        ui.set_ed_type(t.kind.index());
        ui.set_ed_course(self.course_ids.iter().position(|c| *c == t.course_id).unwrap_or(0) as i32);
        ui.set_ed_priority(t.priority as i32);
        ui.set_ed_pomos(t.estimated_pomodoros as i32);
        ui.set_ed_done_pomos(t.completed_pomodoros as i32);
        ui.set_ed_due(ss(t.due_date.clone().unwrap_or_default()));
        ui.set_ed_someday(t.is_someday);
        ui.set_ed_notes(ss(&t.notes));
        ui.set_ed_completed(t.is_completed);
        ui.set_ed_start(ss(t.start_date.clone().unwrap_or_default()));
        self.ed_subs = t.subtasks.clone();
        self.refresh_ed_subs();
        ui.set_show_editor(true);
    }

    fn save_editor(&mut self) -> Option<String> {
        let id = self.editing.clone()?;
        let mut t = self.data.task(&id).cloned()?;
        let ui = self.ui();
        t.title = ui.get_ed_title().to_string();
        t.kind = StudyType::from_index(ui.get_ed_type());
        t.course_id = self.course_ids.get(ui.get_ed_course() as usize).cloned().flatten();
        t.priority = [Priority::None, Priority::Low, Priority::Medium, Priority::High][ui.get_ed_priority().clamp(0, 3) as usize];
        t.estimated_pomodoros = ui.get_ed_pomos() as i64;
        let due = ui.get_ed_due().trim().to_string();
        t.due_date = NaiveDate::parse_from_str(&due, "%Y-%m-%d").ok().map(|d| d.to_string());
        t.is_someday = ui.get_ed_someday();
        t.notes = ui.get_ed_notes().to_string();
        let start = NaiveDate::parse_from_str(ui.get_ed_start().trim(), "%Y-%m-%d").ok();
        let due_day = t.due_date.as_deref().and_then(|d| NaiveDate::parse_from_str(d, "%Y-%m-%d").ok());
        t.start_date = match (start, due_day) {
            (Some(s), Some(d)) if s < d => Some(s.to_string()),
            _ => None,
        };
        t.subtasks = self.ed_subs.iter().filter(|x| !x.title.trim().is_empty()).cloned().collect();
        self.put(TASKS, &id, &t);
        self.after_write();
        Some(id)
    }

    /// Fills and shows the popup menu. `id` tells `menu_picked` what the entries mean.
    fn show_menu(&mut self, id: String, entries: Vec<MenuEntry>) {
        let ui = self.ui();
        ui.set_menu_entries(model(entries));
        ui.set_menu_id(ss(id));
        ui.set_menu_x(self.menu_pos.0);
        ui.set_menu_y(self.menu_pos.1);
        ui.set_menu_open(true);
    }

    fn open_menu(&mut self, kind: &str, key: &str) {
        let item = |t: &str| MenuEntry { text: ss(t), ..Default::default() };
        let sep = || MenuEntry { kind: 1, ..Default::default() };
        let pick = |t: &str, on: bool| MenuEntry { text: ss(t), checked: on, ..Default::default() };
        let ui = self.ui();
        match kind {
            "course" => {
                let id = key.trim_start_matches("course:").to_string();
                self.show_menu(
                    format!("course:{id}"),
                    vec![
                        item("Move to Folder…"),
                        item("Rename…"),
                        item("Color…"),
                        sep(),
                        item("Hide Course"),
                        MenuEntry { text: ss("Delete Course and Its Items"), danger: true, ..Default::default() },
                    ],
                );
            }
            "folder" => self.show_menu(
                format!("folder:{key}"),
                vec![item("Rename…"), sep(), MenuEntry { text: ss("Delete Folder, Its Courses and Items"), danger: true, ..Default::default() }],
            ),
            "qa-type" => {
                let cur = ui.get_qa_type();
                self.show_menu("qa-type".into(), ["Task", "Test", "Week Study"].iter().enumerate().map(|(i, t)| pick(t, i as i32 == cur)).collect());
            }
            "qa-due" => {
                let cur = ui.get_qa_due();
                self.show_menu("qa-due".into(), ["No date", "Today", "Tomorrow", "In 2 days", "Next week"].iter().enumerate().map(|(i, t)| pick(t, i as i32 == cur)).collect());
            }
            "sort" => {
                let cur = self.sort;
                self.show_menu("sort".into(), ["Due Date", "Priority", "Course", "Study Type"].iter().enumerate().map(|(i, t)| pick(t, i as i32 == cur)).collect());
            }
            "qa-course" => {
                let cur = ui.get_qa_course() as usize;
                let mut entries = vec![];
                let mut map = vec![];
                entries.push(pick("No course", cur == 0));
                map.push(0usize);
                for sem in &self.data.semesters {
                    let courses: Vec<&Course> = self.data.courses.iter().filter(|c| c.semester_id == sem.id).collect();
                    if courses.is_empty() {
                        continue;
                    }
                    entries.push(MenuEntry { text: ss(&sem.name), kind: 2, ..Default::default() });
                    map.push(usize::MAX);
                    for c in courses {
                        let idx = self.course_ids.iter().position(|x| x.as_deref() == Some(c.id.as_str())).unwrap_or(0);
                        entries.push(MenuEntry { text: ss(&c.name), checked: idx == cur, tint: hexcol(&c.color_hex), has_tint: true, ..Default::default() });
                        map.push(idx);
                    }
                }
                self.qa_course_map = map;
                self.show_menu("qa-course".into(), entries);
            }
            _ => {}
        }
    }

    fn menu_picked(&mut self, id: &str, i: usize) {
        let ui = self.ui();
        if let Some(cid) = id.strip_prefix("course:") {
            let Some(c) = self.data.courses.iter().find(|c| c.id == cid).cloned() else { return };
            match i {
                0 => {
                    let entries: Vec<MenuEntry> = std::iter::once(MenuEntry { text: ss("Move to folder"), kind: 2, ..Default::default() })
                        .chain(self.data.semesters.iter().map(|s| MenuEntry { text: ss(&s.name), checked: s.id == c.semester_id, ..Default::default() }))
                        .collect();
                    self.show_menu(format!("move:{cid}"), entries);
                }
                1 => {
                    self.rename_target = Some((1, c.id.clone()));
                    ui.set_rename_title(ss("Rename course"));
                    ui.set_rename_text(ss(&c.name));
                    ui.set_show_rename(true);
                }
                2 => {
                    ui.set_color_course_id(ss(&c.id));
                    ui.set_color_course_name(ss(&c.name));
                    ui.set_color_course_current(hexcol(&c.color_hex));
                    ui.set_show_course_color(true);
                }
                4 => {
                    let mut c = c;
                    c.is_visible = false;
                    self.put(COURSES, &c.id.clone(), &c);
                    self.after_write();
                }
                5 => {
                    self.delete_course(&c.id);
                    self.after_write();
                }
                _ => {}
            }
        } else if let Some(cid) = id.strip_prefix("move:") {
            if i >= 1 {
                if let Some(s) = self.data.semesters.get(i - 1).cloned() {
                    self.move_course(cid, &s.id);
                }
            }
        } else if let Some(sid) = id.strip_prefix("folder:") {
            let Some(s) = self.data.semesters.iter().find(|s| s.id == sid).cloned() else { return };
            match i {
                0 => {
                    self.rename_target = Some((0, s.id.clone()));
                    ui.set_rename_title(ss("Rename folder"));
                    ui.set_rename_text(ss(&s.name));
                    ui.set_show_rename(true);
                }
                2 => {
                    for c in self.data.courses.clone().iter().filter(|c| c.semester_id == s.id) {
                        self.delete_course(&c.id);
                    }
                    let _ = self.store.lock().unwrap().delete(SEMESTERS, &s.id);
                    self.after_write();
                }
                _ => {}
            }
        } else {
            match id {
                "qa-type" => ui.set_qa_type(i as i32),
                "qa-due" => ui.set_qa_due(i as i32),
                "qa-course" => {
                    if let Some(&idx) = self.qa_course_map.get(i) {
                        if idx != usize::MAX {
                            ui.set_qa_course(idx as i32);
                        }
                    }
                }
                "sort" => {
                    self.sort = i as i32;
                    ui.set_sort_index(i as i32);
                    self.refresh();
                }
                _ => {}
            }
        }
    }

    fn refresh_ed_subs(&self) {
        let subs: Vec<SubData> = self.ed_subs.iter().map(|x| SubData { id: ss(&x.id), title: ss(&x.title), done: x.done, due: ss("") }).collect();
        self.ui().set_ed_subs(model(subs));
    }

    fn move_course(&mut self, course_id: &str, semester_id: &str) {
        let Some(mut c) = self.data.courses.iter().find(|c| c.id == course_id).cloned() else { return };
        if c.semester_id == semester_id {
            return;
        }
        c.semester_id = semester_id.to_string();
        c.sort_order = self.data.courses.iter().filter(|x| x.semester_id == semester_id).map(|x| x.sort_order).max().unwrap_or(0) + 1;
        self.put(COURSES, course_id, &c);
        if let Some(mut s) = self.data.semesters.iter().find(|s| s.id == semester_id).cloned() {
            if !s.is_expanded {
                s.is_expanded = true;
                self.put(SEMESTERS, semester_id, &s);
            }
        }
        self.after_write();
        let name = self.data.semesters.iter().find(|s| s.id == semester_id).map(|s| s.name.clone()).unwrap_or_default();
        self.banner(&format!("Moved {} to {}.", c.name, name));
    }

    /// A course row at `index` was dragged `dy` pixels: find the folder under the drop point.
    fn drop_course(&mut self, index: usize, dy: f32) {
        let h = |k: i32| if k == 2 { 19.0 } else { 38.0 };
        let Some((_, key)) = self.nav_meta.get(index).cloned() else { return };
        let Some(course_id) = key.strip_prefix("course:").map(String::from) else { return };
        let mut top = 0.0f32;
        let mut tops = vec![];
        for (k, _) in &self.nav_meta {
            tops.push(top);
            top += h(*k);
        }
        let target_y = tops[index] + h(self.nav_meta[index].0) / 2.0 + dy;
        let Some(j) = tops.iter().enumerate().rev().find(|(_, t)| **t <= target_y).map(|(j, _)| j) else { return };
        let (kind, tkey) = self.nav_meta[j].clone();
        let semester = match kind {
            1 => Some(tkey),
            3 => tkey.strip_prefix("course:").and_then(|cid| self.data.courses.iter().find(|c| c.id == cid)).map(|c| c.semester_id.clone()),
            _ => None,
        };
        match semester {
            Some(sid) => self.move_course(&course_id, &sid),
            None => self.refresh(),
        }
    }

    fn day_label(d: NaiveDate) -> String {
        d.format("%b %-d").to_string()
    }

    // ---------------- rendering ----------------
    fn list_title(&self) -> (String, String) {
        if let Some(cid) = self.view.strip_prefix("course:") {
            if let Some(c) = self.data.courses.iter().find(|c| c.id == cid) {
                let sem = self.data.semesters.iter().find(|s| s.id == c.semester_id).map(|s| s.name.clone()).unwrap_or_default();
                return (c.name.clone(), sem);
            }
        }
        (SMART_LISTS.iter().find(|l| l.0 == self.view).map(|l| l.1).unwrap_or("Today").to_string(), String::new())
    }

    fn task_color(&self, t: &Task) -> Color {
        match self.data.course(&t.course_id) {
            Some(c) => hexcol(&c.color_hex),
            None => match t.priority {
                Priority::High => hexcol("#E57373"),
                Priority::Medium => hexcol("#FFB74D"),
                Priority::Low => hexcol("#64B5F6"),
                Priority::None => hexcol("#889392"),
            },
        }
    }

    fn row(&self, t: &Task) -> TaskRowData {
        let today = Local::now().date_naive();
        let due = t.due_date.as_deref().and_then(|d| NaiveDate::parse_from_str(&d[..d.len().min(10)], "%Y-%m-%d").ok());
        let due_label = due
            .map(|d| {
                let diff = (d - today).num_days();
                match diff {
                    0 => "Today".into(),
                    1 => "Tomorrow".into(),
                    -1 => "Yesterday".into(),
                    _ if d.year() == today.year() => d.format("%b %-d").to_string(),
                    _ => d.format("%b %-d, %Y").to_string(),
                }
            })
            .unwrap_or_default();
        let mut sub = vec![];
        if t.kind != StudyType::Task {
            sub.push(t.kind.label().to_string());
        }
        if t.priority != Priority::None {
            sub.push(format!("{:?} priority", t.priority));
        }
        if !t.subtasks.is_empty() {
            sub.push(format!("{}/{} steps", t.subtasks_done(), t.subtasks.len()));
        }
        let due_label = match t.span() {
            Some((a, b)) if a != b => format!("{} – {}", App::day_label(a), App::day_label(b)),
            _ => due_label,
        };
        let expanded = self.expanded.contains(&t.id) && !t.subtasks.is_empty();
        let subs: Vec<SubData> = if expanded {
            t.subtasks
                .iter()
                .map(|x| SubData {
                    id: ss(&x.id),
                    title: ss(&x.title),
                    done: x.done,
                    due: ss(x.due.as_deref().and_then(|d| NaiveDate::parse_from_str(d, "%Y-%m-%d").ok()).map(|d| d.format("%a, %b %-d").to_string()).unwrap_or_default()),
                })
                .collect()
        } else {
            t.subtasks.iter().map(|x| SubData { id: ss(&x.id), ..Default::default() }).collect()
        };
        let active = self.timer.active_task.as_deref() == Some(&t.id);
        TaskRowData {
            id: ss(&t.id),
            title: ss(&t.title),
            sub: ss(sub.join(" · ")),
            tint: self.task_color(t),
            done: t.is_completed,
            active,
            running: active && self.timer.status == 1,
            pomos: ss(format!("{}/{} Pomodoros", t.completed_pomodoros, t.estimated_pomodoros)),
            due: ss(due_label),
            overdue: !t.is_completed && due.map(|d| d < today).unwrap_or(false),
            header: false,
            header_name: ss(""),
            steps: ss(if t.subtasks.is_empty() { String::new() } else { format!("{}/{}", t.subtasks_done(), t.subtasks.len()) }),
            expanded,
            subs: model(subs),
        }
    }

    fn refresh(&mut self) {
        // Anything may have changed (background, timer): let the backdrop loop look again.
        wake_anim();
        let Some(ui) = self.ui.upgrade() else { return };
        self.apply_theme();
        let d = &self.data;
        let s = &d.settings;

        // shell
        let name = d.profile.username.trim().to_string();
        ui.set_needs_onboarding(name.is_empty() || self.onboarding_active);
        ui.set_initial(ss(name.chars().next().map(|c| c.to_uppercase().to_string()).unwrap_or("?".into())));
        ui.set_username(ss(&name));
        ui.set_profile_subtitle(ss(d.profile.subtitle()));
        ui.set_education(ss(if d.profile.education.is_empty() { "college" } else { d.profile.education.as_str() }));
        ui.set_degree_name(ss(&d.profile.degree_name));
        let avatar = if d.profile.avatar_jpeg_b64.is_empty() { None } else {
            use std::hash::{Hash, Hasher};
            let mut hs = std::collections::hash_map::DefaultHasher::new();
            d.profile.avatar_jpeg_b64.hash(&mut hs);
            let key = hs.finish();
            match &self.avatar_cache {
                Some((k, img)) if *k == key => Some(img.clone()),
                _ => {
                    let img = base64::engine::general_purpose::STANDARD
                        .decode(&d.profile.avatar_jpeg_b64)
                        .ok()
                        .and_then(|b| image::load_from_memory(&b).ok())
                        .map(|i| {
                            let i = i.to_rgba8();
                            rgba_image(i.as_raw(), i.width(), i.height())
                        });
                    self.avatar_cache = img.clone().map(|i| (key, i));
                    img
                }
            }
        };
        ui.set_has_avatar(avatar.is_some());
        ui.set_avatar(avatar.unwrap_or_default());
        ui.set_view(ss(&self.view));

        // navigation drawer
        let mut nav = vec![NavItem { key: ss("focus"), title: ss("Focus Timer"), icon: ss("timer"), trailing: ss(""), count: ss(""), ..Default::default() }];
        let icons = ["sun", "sunrise", "calendar", "calendar", "calendar", "inbox", "star", "done", "alert", "stack", "flag", "flag", "flag"];
        for (i, (key, title)) in SMART_LISTS.iter().enumerate() {
            if *key != "today" && !s.list_visible(key) {
                continue;
            }
            let tasks = d.list(key, "");
            nav.push(NavItem { key: ss(*key), title: ss(*title), icon: ss(icons[i]), trailing: ss(fmt_minutes(d.remaining_minutes(&tasks))), count: ss(tasks.len().to_string()), ..Default::default() });
        }
        nav.push(NavItem { key: ss("calendar"), title: ss("Calendar"), icon: ss("calendar"), ..Default::default() });
        nav.push(NavItem { kind: 2, ..Default::default() });
        for sem in &d.semesters {
            let courses: Vec<&Course> = d.courses.iter().filter(|c| c.semester_id == sem.id && c.is_visible).collect();
            let tasks: Vec<&Task> = d.tasks.iter().filter(|t| !t.is_completed && courses.iter().any(|c| t.course_id.as_deref() == Some(&c.id))).collect();
            nav.push(NavItem { key: ss(&sem.id), title: ss(&sem.name), icon: ss("folder"), trailing: ss(fmt_minutes(d.remaining_minutes(&tasks))), count: ss(tasks.len().to_string()), kind: 1, expanded: sem.is_expanded, ..Default::default() });
            if sem.is_expanded {
                for c in courses {
                    let key = format!("course:{}", c.id);
                    let tasks = d.list(&key, "");
                    nav.push(NavItem { key: ss(&key), title: ss(&c.name), icon: ss(""), trailing: ss(fmt_minutes(d.remaining_minutes(&tasks))), count: ss(tasks.len().to_string()), dot: hexcol(&c.color_hex), has_dot: true, kind: 3, expanded: false });
                }
            }
        }
        self.nav_meta = nav.iter().map(|n| (n.kind, n.key.to_string())).collect();
        ui.set_nav(model(nav));
        ui.set_semester_names(strings(d.semesters.iter().map(|s| s.name.clone())));

        // course pickers (grouped by semester)
        let mut names = vec!["No course".to_string()];
        let mut ids = vec![None];
        for sem in &d.semesters {
            for c in d.courses.iter().filter(|c| c.semester_id == sem.id) {
                names.push(format!("{} · {}", sem.name, c.name));
                ids.push(Some(c.id.clone()));
            }
        }
        self.course_ids = ids;
        ui.set_course_names(strings(names));
        let short: Vec<String> = std::iter::once("No course".to_string())
            .chain(self.course_ids.iter().flatten().map(|id| d.courses.iter().find(|c| c.id == *id).map(|c| c.name.clone()).unwrap_or_default()))
            .collect();
        ui.set_course_short_names(strings(short));

        // task list
        if self.view != "calendar" && self.view != "focus" {
            let (title, badge) = self.list_title();
            ui.set_list_title(ss(title));
            ui.set_list_badge(ss(badge));
            let (est, left, elapsed, done) = d.metrics(&self.view);
            ui.set_m_values(strings([fmt_minutes(est), left.to_string(), fmt_minutes(elapsed / 60), done.to_string()]));
            let mut tasks: Vec<Task> = d.list(&self.view, &self.search).into_iter().cloned().collect();
            match self.sort {
                1 => tasks.sort_by(|a, b| b.priority.cmp(&a.priority).then(a.sort_order.cmp(&b.sort_order))),
                2 => tasks.sort_by_key(|t| (d.course(&t.course_id).map(|c| c.name.clone()).unwrap_or("~".into()), t.sort_order)),
                3 => tasks.sort_by_key(|t| (t.kind.index(), t.sort_order)),
                _ => tasks.sort_by_key(|t| (t.due_date.clone().unwrap_or("9999".into()), t.sort_order)),
            }
            let mut rows = vec![];
            let mut groups: Vec<(Option<&Course>, Vec<&Task>)> = d.courses.iter().map(|c| (Some(c), tasks.iter().filter(|t| t.course_id.as_deref() == Some(&c.id)).collect())).collect();
            groups.push((None, tasks.iter().filter(|t| d.course(&t.course_id).is_none()).collect()));
            for (c, ts) in groups {
                if ts.is_empty() {
                    continue;
                }
                rows.push(TaskRowData {
                    header: true,
                    header_name: ss(format!("{}  {}", c.map(|c| c.name.as_str()).unwrap_or("No course"), ts.len())),
                    tint: c.map(|c| hexcol(&c.color_hex)).unwrap_or(hexcol("#889392")),
                    ..Default::default()
                });
                rows.extend(ts.iter().map(|t| self.row(t)));
            }
            ui.set_empty_text(ss(if self.search.is_empty() { "Nothing here. Add a study task above.".into() } else { format!("No tasks match “{}”.", self.search) }));
            ui.set_rows(model(rows));
        }

        // calendar
        if self.view == "calendar" {
            ui.set_month_title(ss(self.month.format("%B %Y").to_string()));
            let lead = self.month.weekday().num_days_from_sunday() as i64;
            let start = self.month - chrono::Duration::days(lead);
            let today = Local::now().date_naive();
            let filter = ["all", "test", "week_study", "task"][self.cal_filter.clamp(0, 3) as usize];
            // Multi-day items (study weeks) become bars across their days, packed into lanes per week.
            let mut week_bars: Vec<WeekBars> = vec![];
            let mut lanes_per_row = [0i32; 6];
            let mut bar_lanes: Vec<Vec<i32>> = vec![vec![]; 42];
            for row in 0..6 {
                let first = start + chrono::Duration::days(row * 7);
                let last = first + chrono::Duration::days(6);
                let mut items: Vec<(&Task, NaiveDate, NaiveDate)> = d
                    .tasks
                    .iter()
                    .filter(|t| filter == "all" || serde_json::to_value(t.kind).unwrap() == filter)
                    .filter(|t| d.course(&t.course_id).map(|c| c.is_visible).unwrap_or(true))
                    .filter_map(|t| t.span().filter(|(a, b)| a != b && *a <= last && *b >= first).map(|(a, b)| (t, a, b)))
                    .collect();
                items.sort_by_key(|(t, a, _)| (*a, t.sort_order));
                let mut lane_ends: Vec<i64> = vec![];
                let mut bars = vec![];
                for (t, a, b) in items {
                    let sc = (a - first).num_days().max(0);
                    let ec = (b - first).num_days().min(6);
                    let lane = match lane_ends.iter().position(|e| *e < sc) {
                        Some(l) => {
                            lane_ends[l] = ec;
                            l
                        }
                        None => {
                            lane_ends.push(ec);
                            lane_ends.len() - 1
                        }
                    };
                    let cname = d.course(&t.course_id).map(|c| format!("{} • ", c.name)).unwrap_or_default();
                    bars.push(BarData {
                        id: ss(&t.id),
                        label: ss(format!("{cname}{}", t.title)),
                        tint: self.task_color(t),
                        done: t.is_completed,
                        col: sc as i32,
                        span: (ec - sc + 1) as i32,
                        lane: lane as i32,
                        cut_left: a < first,
                        cut_right: b > last,
                        steps: ss(if t.subtasks.is_empty() { String::new() } else { format!("{}/{}", t.subtasks_done(), t.subtasks.len()) }),
                    });
                }
                lanes_per_row[row as usize] = lane_ends.len().min(4) as i32;
                for b in &bars {
                    for c in b.col..b.col + b.span {
                        bar_lanes[(row * 7) as usize + c as usize].push(b.lane);
                    }
                }
                week_bars.push(WeekBars { bars: model(bars) });
            }
            ui.set_week_bars(model(week_bars));
            let days: Vec<DayData> = (0..42)
                .map(|i| {
                    let day = start + chrono::Duration::days(i);
                    let reserved = lanes_per_row[(i / 7) as usize];
                    let lanes = &bar_lanes[i as usize];
                    let hidden_from: Vec<i32> = (0..=5).map(|k| lanes.iter().filter(|l| **l >= k).count() as i32).collect();
                    let key = day.to_string();
                    let mut evs: Vec<&Task> = d
                        .tasks
                        .iter()
                        .filter(|t| !t.is_multi_day() && t.due_date.as_deref().map(|x| &x[..x.len().min(10)]) == Some(key.as_str()))
                        .filter(|t| filter == "all" || serde_json::to_value(t.kind).unwrap() == filter)
                        .filter(|t| d.course(&t.course_id).map(|c| c.is_visible).unwrap_or(true))
                        .collect();
                    evs.sort_by_key(|t| (t.is_completed, t.sort_order));
                    let events: Vec<EventData> = evs
                        .iter()
                        .take(4)
                        .map(|t| {
                            let cname = d.course(&t.course_id).map(|c| format!("{} • ", c.name)).unwrap_or_default();
                            let label = if t.kind == StudyType::Task { format!("{cname}{}", t.title) } else { format!("{cname}{}: {}", t.kind.label(), t.title) };
                            EventData { id: ss(&t.id), label: ss(label), tint: self.task_color(t), done: t.is_completed }
                        })
                        .collect();
                    DayData {
                        day: ss(day.day().to_string()),
                        key: ss(&key),
                        in_month: day.month() == self.month.month(),
                        today: day == today,
                        events: model(events),
                        event_count: evs.len() as i32,
                        reserved,
                        hidden_from: model(hidden_from),
                    }
                })
                .collect();
            ui.set_days(model(days));
        }

        // focus picker + status panel
        let open: Vec<Task> = d.list("all", "").into_iter().cloned().collect();
        let mut fnames = vec!["No task".to_string()];
        let mut fids = vec![None];
        for t in &open {
            fnames.push(d.course(&t.course_id).map(|c| format!("{} — {}", c.name, t.title)).unwrap_or(t.title.clone()));
            fids.push(Some(t.id.clone()));
        }
        ui.set_focus_task_index(fids.iter().position(|f| *f == self.timer.active_task).unwrap_or(0) as i32);
        self.focus_ids = fids;
        ui.set_focus_task_names(strings(fnames));
        ui.set_queue(model(d.list("today", "").into_iter().map(|t| self.row(t)).collect()));
        let today = Local::now().date_naive();
        let sessions = d.focus_sessions_on(today);
        let secs: i64 = sessions.iter().map(|s| s.duration_seconds).sum();
        ui.set_focus_today(ss(fmt_minutes(secs / 60)));
        ui.set_focus_sessions(ss(format!("{} session{} completed", sessions.len(), if sessions.len() == 1 { "" } else { "s" })));
        let earliest_hour = sessions.iter().map(|s| local_hour(s.started_at)).min().unwrap_or(9).min(9);
        let start_ms = Local::now().with_hour(earliest_hour).and_then(|t| t.with_minute(0)).and_then(|t| t.with_second(0)).map(|t| t.timestamp_millis()).unwrap_or(now_ms());
        let end_ms = now_ms().max(start_ms + 3_600_000);
        let span = (end_ms - start_ms) as f32;
        ui.set_blocks(model(
            sessions
                .iter()
                .map(|s| {
                    let cname = d.course(&s.course_id).map(|c| c.name.clone()).unwrap_or("No course".into());
                    let tname = s.task_id.as_deref().and_then(|id| d.task(id)).map(|t| t.title.clone()).unwrap_or("No task".into());
                    Block {
                        x: ((s.started_at - start_ms) as f32 / span).max(0.0),
                        w: s.duration_seconds as f32 * 1000.0 / span,
                        tip: ss(format!("{cname} — {tname}\n{} · {}", hm(s.started_at), fmt_minutes(s.duration_seconds / 60))),
                    }
                })
                .collect(),
        ));
        ui.set_tl_start(ss(hm(start_ms)));
        ui.set_tl_end(ss(hm(end_ms)));
        ui.set_ranking_on(s.enable_focus_ranking);
        if s.enable_focus_ranking {
            let week_ago = now_ms() - 7 * 86_400_000;
            let mut totals: HashMap<Option<String>, i64> = HashMap::new();
            for fs in d.sessions.iter().filter(|x| x.mode == SessionMode::Pomodoro && x.started_at > week_ago) {
                *totals.entry(fs.course_id.clone()).or_default() += fs.duration_seconds;
            }
            let mut v: Vec<_> = totals.into_iter().collect();
            v.sort_by(|a, b| b.1.cmp(&a.1));
            let max = v.first().map(|x| x.1).unwrap_or(1).max(1) as f32;
            ui.set_ranking(model(
                v.into_iter()
                    .take(5)
                    .map(|(cid, secs)| {
                        let c = d.course(&cid);
                        RankData { name: ss(c.map(|c| c.name.clone()).unwrap_or("No course".into())), value: ss(fmt_minutes(secs / 60)), frac: secs as f32 / max, tint: c.map(|c| hexcol(&c.color_hex)).unwrap_or(hexcol("#6BD7DA")) }
                    })
                    .collect(),
            ));
        }
        ui.set_forest_on(s.enable_forest);
        ui.set_floating_sidebar(s.floating_sidebar);
        ui.set_forest_count(sessions.len() as i32);
        ui.set_rotate_indicator(s.rotate_background_every_session);
        let ui = self.ui();
        ui.set_noise_names(strings(NOISES.iter().map(|n| n.1.to_string())));
        ui.set_noise_label(ss(NOISES.iter().find(|n| n.0 == self.data.settings.white_noise).map(|n| n.1).unwrap_or("Off")));

        self.refresh_settings();
        self.refresh_timer();
    }

    fn refresh_timer(&self) {
        let Some(ui) = self.ui.upgrade() else { return };
        let secs = self.display_seconds().max(0);
        let text = format!("{:02}:{:02}", secs / 60, secs % 60);
        ui.set_time_text(ss(&text));
        ui.set_mode_label(ss(MODES[self.timer.mode]));
        ui.set_mode_index(self.timer.mode as i32);
        ui.set_timer_status(self.timer.status);
        ui.set_stopwatch(self.timer.mode == 3);
        ui.set_start_label(ss(if self.timer.mode == 0 || self.timer.mode == 3 { "Start to Focus".to_string() } else { format!("Start {}", MODES[self.timer.mode]) }));
        let p = self.progress().clamp(0.0, 1.0);
        ui.set_progress(p);
        let (lit, dim) = ticks(p);
        ui.set_lit_ticks(ss(lit));
        ui.set_dim_ticks(ss(dim));
        ui.set_arc(ss(arc(p)));
        let task = self.timer.active_task.as_deref().and_then(|id| self.data.task(id));
        ui.set_pill_task(ss(task.map(|t| t.title.clone()).unwrap_or(MODES[self.timer.mode].to_string())));
        ui.set_show_pill(self.timer.status != 0 || task.is_some());
        // Sidebar "Focus Timer" row shows the live countdown.
        if self.timer.status != 0 {
            let nav = ui.get_nav();
            if let Some(mut first) = slint::Model::row_data(&nav, 0) {
                first.trailing = ss(&text);
                slint::Model::set_row_data(&nav, 0, first);
            }
        }
        tray_update(if self.timer.status == 0 { "College Pomodoro".into() } else { format!("{} — {}", MODES[self.timer.mode], text) });
        // Pairing countdown
        if self.pair_open {
            match self.sync.pairing_code() {
                Some((code, left)) => {
                    ui.set_pair_code(ss(code));
                    ui.set_pair_left(ss(format!("Code expires in {}:{:02}. One wrong attempt cancels it.", left / 60, left % 60)));
                }
                None => {
                    ui.set_pair_code(ss(""));
                    ui.set_pair_left(ss("Pairing closed."));
                }
            }
        }
    }

    fn refresh_settings(&mut self) {
        let ui = self.ui();
        let s = self.data.settings.clone();
        ui.set_st(SettingsData {
            play_completion_sound: s.play_completion_sound,
            add_new_tasks_on_top: s.add_new_tasks_on_top,
            enable_focus_ranking: s.enable_focus_ranking,
            enable_forest: s.enable_forest,
            enable_group: s.enable_group,
            pomodoro_index: (s.pomodoro_minutes - 15).clamp(0, 75) as i32,
            short_index: (s.short_break_minutes - 1).clamp(0, 29) as i32,
            long_index: (s.long_break_minutes - 5).clamp(0, 55) as i32,
            after_index: (s.long_break_after - 2).clamp(0, 6) as i32,
            auto_start_next_pomodoro: s.auto_start_next_pomodoro,
            auto_start_break: s.auto_start_break,
            disable_break: s.disable_break,
            alarm_index: ALARMS.iter().position(|a| a.0 == s.alarm_sound).unwrap_or(0) as i32,
            alarm_volume: s.alarm_volume as f32,
            noise_index: NOISES.iter().position(|a| a.0 == s.white_noise).unwrap_or(0) as i32,
            noise_volume: s.white_noise_volume as f32,
            theme_index: ["dark", "light", "system"].iter().position(|m| *m == s.theme_mode).unwrap_or(0) as i32,
            sync_theme_globally: s.sync_theme_globally,
            rotate_background: s.rotate_background_every_session,
        });
        ui.set_smart_toggles(model(
            ["overdue", "tomorrow", "this_week", "next_7_days", "high_priority", "medium_priority", "low_priority", "planned", "all", "someday", "events", "completed"]
                .iter()
                .map(|k| ToggleData { key: ss(*k), title: ss(SMART_LISTS.iter().find(|l| l.0 == *k).unwrap().1), on: s.list_visible(k) })
                .collect(),
        ));
        let mut prow = vec![];
        for sem in &self.data.semesters {
            prow.push(ProjectRow { kind: 0, id: ss(&sem.id), name: ss(&sem.name), tint: Color::default(), visible: true });
            for c in self.data.courses.iter().filter(|c| c.semester_id == sem.id) {
                prow.push(ProjectRow { kind: 1, id: ss(&c.id), name: ss(&c.name), tint: hexcol(&c.color_hex), visible: c.is_visible });
            }
        }
        ui.set_project_rows(model(prow));
        let dark = self.is_dark();
        let mut sw = vec![Swatch {
            id: ss("dynamic_background"),
            name: ss("Match Timer Background"),
            tint: col(theme::scheme(self.bg_seed(&self.background_id()), dark).primary),
            selected: s.color_source == "dynamic_background",
        }];
        for p in scenes::presets() {
            sw.push(Swatch { id: ss(&p.id), name: ss(&p.name), tint: col(theme::scheme(Rgb::from_hex(&p.seed).unwrap(), dark).primary), selected: s.color_source == p.id });
        }
        ui.set_swatches(model(sw));
        // Scene gallery (only rendered when the Appearance tab is open; thumbnails are cached).
        if ui.get_show_settings() && ui.get_settings_tab() == 4 {
            let bg = self.background_id();
            let mut rows: Vec<SceneRow> = vec![];
            let all = scenes::scenes();
            let cats = scenes::categories();
            // Built-in scenes grouped by category (heading row, then rows of four), then your own backgrounds.
            for cat in cats {
                let mut thumbs: Vec<SceneThumb> = vec![];
                for sc in all.iter().filter(|s| s.category.as_deref().unwrap_or(&cats[0]) == cat) {
                    let img = self.thumb(&sc.id);
                    thumbs.push(SceneThumb { id: ss(&sc.id), name: ss(&sc.name), img, selected: bg == sc.id, custom: false });
                }
                rows.push(SceneRow { title: ss(cat), items: model(vec![]) });
                rows.extend(thumbs.chunks(4).map(|c| SceneRow { title: ss(""), items: model(c.to_vec()) }));
            }
            let mut thumbs: Vec<SceneThumb> = vec![];
            let customs: Vec<(String,)> = self.custom.iter().map(|c| (c.id.clone(),)).collect();
            for (id,) in customs {
                let img = self.thumb(&id);
                thumbs.push(SceneThumb { id: ss(&id), name: ss("Custom"), img, selected: bg == id, custom: true });
            }
            thumbs.push(SceneThumb { id: ss("__add"), name: ss(""), img: Image::default(), selected: false, custom: false });
            rows.push(SceneRow { title: ss("Your Backgrounds"), items: model(vec![]) });
            rows.extend(thumbs.chunks(4).map(|c| SceneRow { title: ss(""), items: model(c.to_vec()) }));
            ui.set_scene_rows(model(rows));
        }
        // Sync
        let peers = self.sync.peers();
        let status = if peers.is_empty() { "Not paired yet".to_string() } else if self.sync.is_online() { "Online".to_string() } else { "Paired device not reachable".to_string() };
        ui.set_sync_status(ss(format!("{status} · Last synced: {}", self.sync.last_synced().map(fmt_relative).unwrap_or("never".into()))));
        ui.set_sync_online(self.sync.is_online());
        ui.set_sync_error(ss(if peers.is_empty() { String::new() } else { self.sync.last_error().unwrap_or_default() }));
        ui.set_peers(model(
            peers
                .iter()
                .map(|p| PeerData {
                    id: ss(&p.device_id),
                    name: ss(&p.name),
                    detail: ss(format!("{} · last synced {}", if p.platform == "macos" { "Mac" } else { "Windows" }, p.last_synced.map(fmt_relative).unwrap_or("never".into()))),
                })
                .collect(),
        ));
        ui.set_found(model(
            self.sync.discovered().iter().map(|f| FoundData { id: ss(&f.device_id), name: ss(&f.name), selected: self.selected_found.as_deref() == Some(&f.device_id) }).collect(),
        ));
        ui.set_pair_address(ss(format!(
            "If this PC isn't listed on the Mac, enter its address there: {}",
            pomodoro_core::sync::local_ipv4s().iter().map(|ip| format!("{ip}:{}", self.sync.port())).collect::<Vec<_>>().join("  or  ")
        )));
        ui.set_joining(self.joining);
        ui.set_join_error(ss(&self.join_error));
        // Cloud sync (iCloud Drive / Google Drive folder)
        {
            use pomodoro_core::cloud::{Provider, Status};
            let c = &self.cloud;
            let prov = c.provider();
            ui.set_cloud_provider(ss(prov.as_str()));
            let (state, text) = match c.status() {
                Status::NotConnected => (0, "Not connected".to_string()),
                Status::Syncing => (1, "Syncing…".to_string()),
                Status::Synced(t) => (2, format!("Synced · {}", fmt_relative(t))),
                Status::Issue(m) => (3, format!("Sync issue — {m}")),
            };
            ui.set_cloud_state(if prov == Provider::None { 0 } else { state });
            ui.set_cloud_status(ss(if prov == Provider::None { "Not connected".to_string() } else { text }));
            let root = c.root();
            let friendly = match (&root, prov) {
                (Some(r), Provider::ICloud) if Some(r.clone()) == pomodoro_core::cloud::icloud_root() => "iCloud Drive".to_string(),
                (Some(r), Provider::GDrive) => format!("Google Drive / {}", r.file_name().map(|n| n.to_string_lossy().to_string()).unwrap_or_default()),
                (Some(r), _) => r.display().to_string(),
                _ => String::new(),
            };
            ui.set_cloud_folder(ss(format!("{friendly} / {}", pomodoro_core::cloud::FOLDER_NAME)));
            // Short label for the Drive card: the last two parts of the folder (e.g. "G:\\My Drive").
            ui.set_cloud_gdrive_detail(ss(root.as_ref().map(|r| {
                let parts: Vec<String> = r.components().rev().take(2).map(|c| c.as_os_str().to_string_lossy().trim_end_matches(['\\', '/']).to_string()).collect();
                parts.into_iter().rev().filter(|p| !p.is_empty()).collect::<Vec<_>>().join(" / ")
            }).unwrap_or_default()));
            ui.set_cloud_error(ss(&self.cloud_error));
            ui.set_cloud_devices(model(
                c.devices()
                    .iter()
                    .map(|d| PeerData {
                        id: ss(if d.platform == "macos" { "mac" } else { "pc" }),
                        name: ss(&d.name),
                        detail: ss(if d.is_this { "This PC".to_string() } else { format!("{} · {}", if d.platform == "macos" { "Mac" } else { "Windows" }, fmt_relative(d.updated_at)) }),
                    })
                    .collect(),
            ));
        }
        ui.set_alarm_names(strings(ALARMS.iter().map(|a| a.1.to_string())));
        ui.set_about_data(ss(data_dir().display().to_string()));
    }
}

/// Ask GitHub for a newer release. `manual` shows "up to date" / errors; the launch check stays quiet.
fn check_update(manual: bool) {
    with_app(|a| {
        a.ui().set_update_busy(true);
        if manual {
            a.ui().set_update_status(ss("Checking GitHub for updates…"));
        }
    });
    std::thread::spawn(move || {
        let r = pomodoro_core::updater::check(env!("CARGO_PKG_VERSION"), pomodoro_core::updater::WINDOWS_ASSET);
        let _ = slint::invoke_from_event_loop(move || {
            with_app(|a| {
                let ui = a.ui();
                ui.set_update_busy(false);
                match r {
                    Ok(Some(rel)) => {
                        ui.set_update_available(true);
                        ui.set_update_status(ss(format!("Version {} is available (you have {}).", rel.version, env!("CARGO_PKG_VERSION"))));
                        if !manual {
                            a.banner(&format!("College Pomodoro {} is available — Settings → About → Update & restart.", rel.version));
                        }
                        a.update = Some(rel);
                    }
                    Ok(None) => {
                        ui.set_update_available(false);
                        ui.set_update_status(ss(format!("You're up to date (version {}).", env!("CARGO_PKG_VERSION"))));
                    }
                    Err(e) => {
                        if manual {
                            ui.set_update_status(ss(e));
                        }
                    }
                }
            });
        });
    });
}

fn rand_index(n: usize) -> usize {
    (rand::random::<u64>() as usize) % n.max(1)
}

fn local_hour(ms: i64) -> u32 {
    use chrono::TimeZone;
    Local.timestamp_millis_opt(ms).single().map(|d| d.hour()).unwrap_or(9)
}

fn hm(ms: i64) -> String {
    use chrono::TimeZone;
    Local.timestamp_millis_opt(ms).single().map(|d| d.format("%H:%M").to_string()).unwrap_or_default()
}

/// SVG path commands for the 60-tick dial (viewbox 340×340).
fn ticks(progress: f32) -> (String, String) {
    let (mut lit, mut dim) = (String::new(), String::new());
    for i in 0..60 {
        let a = i as f32 / 60.0 * std::f32::consts::TAU;
        let (r0, r1) = if i % 5 == 0 { (136.0, 152.0) } else { (142.0, 152.0) };
        let seg = format!("M {:.1} {:.1} L {:.1} {:.1} ", 170.0 + r0 * a.sin(), 170.0 - r0 * a.cos(), 170.0 + r1 * a.sin(), 170.0 - r1 * a.cos());
        if (i as f32) / 60.0 < progress { lit.push_str(&seg) } else { dim.push_str(&seg) }
    }
    if lit.is_empty() {
        lit = "M 170 18 L 170 18".into();
    }
    (lit, dim)
}

fn arc(progress: f32) -> String {
    if progress <= 0.002 {
        return String::new();
    }
    let r = 124.0;
    if progress >= 0.999 {
        return format!("M 170 {} A {r} {r} 0 1 1 169.9 {}", 170.0 - r, 170.0 - r);
    }
    let a = progress * std::f32::consts::TAU;
    let large = if progress > 0.5 { 1 } else { 0 };
    format!("M 170 {} A {r} {r} 0 {large} 1 {:.2} {:.2}", 170.0 - r, 170.0 + r * a.sin(), 170.0 - r * a.cos())
}

// ---------------- platform integration ----------------
#[cfg(windows)]
fn notify(title: &str, body: &str) {
    let _ = notify_rust::Notification::new().appname("College Pomodoro").summary(title).body(body).show();
}
#[cfg(not(windows))]
fn notify(title: &str, body: &str) {
    eprintln!("notification: {title} — {body}");
}

#[cfg(windows)]
thread_local! {
    static TRAY: RefCell<Option<tray_icon::TrayIcon>> = const { RefCell::new(None) };
}

#[cfg(windows)]
fn tray_init() {
    use tray_icon::menu::{Menu, MenuItem};
    let png = image::load_from_memory(include_bytes!("../assets/icon-256.png")).unwrap().thumbnail(32, 32).to_rgba8();
    let icon = tray_icon::Icon::from_rgba(png.as_raw().clone(), png.width(), png.height()).ok();
    let menu = Menu::new();
    let _ = menu.append(&MenuItem::with_id("toggle", "Start / Pause", true, None));
    let _ = menu.append(&MenuItem::with_id("show", "Open College Pomodoro", true, None));
    let _ = menu.append(&MenuItem::with_id("quit", "Quit", true, None));
    let mut b = tray_icon::TrayIconBuilder::new().with_tooltip("College Pomodoro").with_menu(Box::new(menu));
    if let Some(i) = icon {
        b = b.with_icon(i);
    }
    if let Ok(t) = b.build() {
        TRAY.with(|c| *c.borrow_mut() = Some(t));
    }
}
#[cfg(windows)]
fn tray_update(text: String) {
    TRAY.with(|t| {
        if let Some(t) = t.borrow().as_ref() {
            let _ = t.set_tooltip(Some(text));
        }
    });
}
#[cfg(windows)]
fn tray_poll() -> Option<String> {
    tray_icon::menu::MenuEvent::receiver().try_recv().ok().map(|e| e.id().0.clone())
}
#[cfg(not(windows))]
fn tray_init() {}
#[cfg(not(windows))]
fn tray_update(_: String) {}
#[cfg(not(windows))]
fn tray_poll() -> Option<String> {
    None
}

thread_local! {
    static APP: RefCell<Option<Rc<RefCell<App>>>> = const { RefCell::new(None) };
}

fn with_app(f: impl FnOnce(&mut App)) {
    APP.with(|a| {
        if let Some(app) = a.borrow().as_ref() {
            if let Ok(mut g) = app.try_borrow_mut() {
                f(&mut g);
            }
        }
    });
}

fn main() -> Result<(), slint::PlatformError> {
    let dir = data_dir();
    let store = Arc::new(Mutex::new(Store::open(&dir.join("pomodoro.sqlite3")).expect("open the local database")));
    store.lock().unwrap().remove_items_of_deleted_courses();
    let ui = AppWindow::new()?;
    let sync = SyncService::new(store.clone(), |e| {
        let _ = slint::invoke_from_event_loop(move || {
            with_app(|app| match e {
                SyncEvent::DataChanged => {
                    app.reload();
                    app.refresh();
                }
                SyncEvent::StatusChanged => app.refresh_settings(),
                SyncEvent::Paired(name) => {
                    app.pair_open = false;
                    app.ui().set_pair_mode(0);
                    app.banner(&format!("Paired with {name}. Syncing now…"));
                    app.refresh_settings();
                }
                SyncEvent::PairingFailed(m) => {
                    app.banner(&m);
                    app.refresh_settings();
                }
            });
        });
    });
    let wifi = sync.clone();
    let cloud = pomodoro_core::cloud::CloudSync::new(store.clone(), move || wifi.device_name(), |e| {
        let _ = slint::invoke_from_event_loop(move || {
            with_app(|app| match e {
                SyncEvent::DataChanged => {
                    app.reload();
                    app.refresh();
                    app.refresh_settings();
                }
                _ => app.refresh_settings(),
            });
        });
    });
    let today = Local::now().date_naive();
    let app = Rc::new(RefCell::new(App {
        ui: ui.as_weak(),
        store,
        sync: sync.clone(),
        cloud: cloud.clone(),
        cloud_error: String::new(),
        audio: Audio::new(),
        data: Data::default(),
        view: "calendar".into(),
        search: String::new(),
        sort: 0,
        month: NaiveDate::from_ymd_opt(today.year(), today.month(), 1).unwrap(),
        cal_filter: 0,
        cal_add_day: String::new(),
        editing: None,
        menu_pos: (0.0, 0.0),
        qa_course_map: vec![],
        rename_target: None,
        ed_subs: Vec::new(),
        expanded: Default::default(),
        nav_meta: Vec::new(),
        timer: TimerState::default(),
        custom: vec![],
        anim: Anim::default(),
        images: HashMap::new(),
        thumbs_pending: false,
        thumbs_gen: 0,
        photo_cache: None,
        avatar_cache: None,
        course_ids: vec![],
        focus_ids: vec![],
        selected_found: None,
        joining: false,
        join_error: String::new(),
        banner_until: None,
        system_dark: ui.get_system_dark(),
        pair_open: false,
        update: None,
        onboarding_active: false,
    }));
    APP.with(|a| *a.borrow_mut() = Some(app.clone()));
    {
        let mut a = app.borrow_mut();
        a.reload();
        a.load_custom();
        a.timer.remaining = a.planned(0);
        ui.set_pomodoro_options(strings((15..=90).map(|m| format!("{m} Minutes"))));
        ui.set_short_options(strings((1..=30).map(|m| format!("{m} Minutes"))));
        ui.set_long_options(strings((5..=60).map(|m| format!("{m} Minutes"))));
        ui.set_after_options(strings((2..=8).map(|m| format!("{m} Pomodoros"))));
        ui.set_device_name(ss(sync.device_name()));
        ui.set_about_version(ss(env!("CARGO_PKG_VERSION")));
        ui.set_about_os(ss(format!("{} {} ({})", if cfg!(windows) { "Windows" } else { std::env::consts::OS }, std::env::consts::ARCH, if cfg!(windows) { "x64 per-user install" } else { "development build" })));
        ui.set_qa_due(1);
        a.refresh();
    }
    sync.start();
    cloud.start();
    tray_init();
    pomodoro_core::updater::cleanup_old();
    check_update(false);

    // ---------- callbacks ----------
    macro_rules! on {
        ($setter:ident, |$app:ident $(, $arg:ident : $t:ty)*| $body:expr) => {{
            ui.$setter(move |$($arg: $t),*| { with_app(|$app| { $body; }); });
        }};
    }
    on!(on_navigate, |a, key: SharedString| {
        a.view = key.to_string();
        a.refresh();
    });
    on!(on_search_changed, |a, q: SharedString| {
        a.search = q.to_string();
        if a.view == "calendar" || a.view == "focus" {
            a.view = "all".into();
        }
        a.refresh();
    });
    on!(on_toggle_semester, |a, id: SharedString| {
        if let Some(mut s) = a.data.semesters.iter().find(|s| s.id == id.as_str()).cloned() {
            s.is_expanded = !s.is_expanded;
            a.put(SEMESTERS, &id, &s);
            a.after_write();
        }
    });
    on!(on_open_settings, |a| {
        a.ui().set_show_settings(true);
        a.refresh_settings();
    });
    on!(on_create_semester, |a, name: SharedString| {
        if !name.trim().is_empty() {
            let order = a.data.semesters.iter().map(|s| s.sort_order).max().unwrap_or(0) + 1;
            a.put(SEMESTERS, &uuid::Uuid::new_v4().to_string(), &Semester { name: name.trim().into(), is_expanded: true, sort_order: order, ..Default::default() });
            a.after_write();
        }
    });
    on!(on_open_menu, |a, kind: SharedString, key: SharedString, x: f32, y: f32| {
        a.menu_pos = (x, y);
        a.open_menu(&kind, &key);
    });
    on!(on_menu_picked, |a, id: SharedString, i: i32| a.menu_picked(&id, i.max(0) as usize));
    on!(on_rename_done, |a, name: SharedString| {
        let name = name.trim().to_string();
        let Some((kind, id)) = a.rename_target.take() else { return };
        if name.is_empty() {
            return;
        }
        if kind == 0 {
            if let Some(mut s) = a.data.semesters.iter().find(|s| s.id == id).cloned() {
                s.name = name;
                a.put(SEMESTERS, &id, &s);
            }
        } else if let Some(mut c) = a.data.courses.iter().find(|c| c.id == id).cloned() {
            c.name = name;
            a.put(COURSES, &id, &c);
        }
        a.after_write();
    });
    on!(on_set_course_color, |a, id: SharedString, color: Color| {
        if let Some(mut c) = a.data.courses.iter().find(|c| c.id == id.as_str()).cloned() {
            c.color_hex = color_hex(color);
            a.put(COURSES, &id, &c);
            a.after_write();
            a.refresh_settings();
        }
    });
    on!(on_create_course, |a, name: SharedString, sem: i32, color: Color| {
        if let (false, Some(s)) = (name.trim().is_empty(), a.data.semesters.get(sem.max(0) as usize).cloned()) {
            let order = a.data.courses.iter().map(|c| c.sort_order).max().unwrap_or(0) + 1;
            let c = Course { semester_id: s.id, name: name.trim().into(), color_hex: color_hex(color), is_visible: true, sort_order: order, ..Default::default() };
            a.put(COURSES, &uuid::Uuid::new_v4().to_string(), &c);
            a.after_write();
        }
    });
    on!(on_sort_changed, |a, i: i32| {
        a.sort = i;
        a.refresh();
    });
    on!(on_quick_add, |a, text: SharedString| {
        let ui = a.ui();
        let today = Local::now().date_naive();
        let due = match ui.get_qa_due() {
            1 => Some(today),
            2 => Some(today + chrono::Duration::days(1)),
            3 => Some(today + chrono::Duration::days(2)),
            4 => Some(today + chrono::Duration::days(7)),
            _ => None,
        };
        let mut course = a.course_ids.get(ui.get_qa_course() as usize).cloned().flatten();
        if course.is_none() {
            course = a.view.strip_prefix("course:").map(String::from);
        }
        let prio = match a.view.as_str() {
            "high_priority" => Priority::High,
            "medium_priority" => Priority::Medium,
            "low_priority" => Priority::Low,
            _ => Priority::None,
        };
        let someday = a.view == "someday";
        a.add_task(&text, StudyType::from_index(ui.get_qa_type()), ui.get_qa_pomos() as i64, course, if someday { None } else { due.map(|d| d.to_string()) }, someday, prio);
        ui.set_qa_pomos(1);
    });
    on!(on_toggle_task, |a, id: SharedString| a.toggle_task(&id));
    on!(on_play_task, |a, id: SharedString| {
        if a.timer.active_task.as_deref() == Some(id.as_str()) && a.timer.status == 1 {
            a.pause();
        } else {
            a.focus_on(&id, true);
        }
    });
    on!(on_open_task, |a, id: SharedString| a.open_editor(&id));
    on!(on_month_shift, |a, n: i32| {
        let today = Local::now().date_naive();
        a.month = if n == 0 {
            NaiveDate::from_ymd_opt(today.year(), today.month(), 1).unwrap()
        } else if n > 0 {
            a.month.checked_add_months(chrono::Months::new(n as u32)).unwrap()
        } else {
            a.month.checked_sub_months(chrono::Months::new((-n) as u32)).unwrap()
        };
        a.refresh();
    });
    on!(on_cal_filter_changed, |a, i: i32| {
        a.cal_filter = i;
        a.refresh();
    });
    on!(on_cal_add, |a, day: SharedString| {
        a.cal_add_day = day.to_string();
        let ui = a.ui();
        let label = NaiveDate::parse_from_str(&day, "%Y-%m-%d").map(|d| d.format("Add to %A, %B %-d").to_string()).unwrap_or_default();
        ui.set_cal_add_title(ss(label));
        ui.set_ca_type(0);
        ui.set_ca_pomos(1);
        ui.set_ca_course(if a.course_ids.len() > 1 { 1 } else { 0 });
        ui.set_show_cal_add(true);
    });
    on!(on_cal_add_confirm, |a, title: SharedString| {
        let ui = a.ui();
        let kind = [StudyType::Test, StudyType::WeekStudy, StudyType::Task][ui.get_ca_type().clamp(0, 2) as usize];
        let course = a.course_ids.get(ui.get_ca_course() as usize).cloned().flatten();
        let day = a.cal_add_day.clone();
        a.add_task(&title, kind, ui.get_ca_pomos() as i64, course, Some(day), false, Priority::None);
        a.ui().set_show_cal_add(false);
    });
    on!(on_editor_save, |a| {
        a.save_editor();
        a.ui().set_show_editor(false);
    });
    on!(on_editor_delete, |a| {
        if let Some(id) = a.editing.take() {
            let _ = a.store.lock().unwrap().delete(TASKS, &id);
            if a.timer.active_task.as_deref() == Some(&id) && a.timer.status == 0 {
                a.timer.active_task = None;
            }
            a.after_write();
        }
        a.ui().set_show_editor(false);
    });
    on!(on_editor_focus, |a| {
        if let Some(id) = a.save_editor() {
            a.ui().set_show_editor(false);
            a.view = "focus".into();
            a.focus_on(&id, true);
        }
    });
    on!(on_editor_toggle_done, |a| {
        if let Some(id) = a.save_editor() {
            a.toggle_task(&id);
        }
        a.ui().set_show_editor(false);
    });
    on!(on_editor_due_shortcut, |a, n: i32| {
        let today = Local::now().date_naive();
        a.ui().set_ed_due(ss(if n < 0 { String::new() } else { (today + chrono::Duration::days(n as i64)).to_string() }));
    });
    on!(on_timer_start, |a| a.start());
    on!(on_timer_pause, |a| a.pause());
    on!(on_timer_complete, |a| a.complete());
    on!(on_timer_reset, |a| a.reset());
    on!(on_set_mode, |a, m: i32| a.set_mode(m.clamp(0, 3) as usize));
    on!(on_set_focus_task, |a, i: i32| {
        a.timer.active_task = a.focus_ids.get(i as usize).cloned().flatten();
        a.refresh();
    });
    on!(on_toggle_fullscreen, |a| {
        let ui = a.ui();
        let w = ui.window();
        w.set_fullscreen(!w.is_fullscreen());
    });

    // settings
    on!(on_set_bool, |a, key: SharedString, v: bool| a.update_settings(|s| s[key.as_str()] = v.into()));
    on!(on_set_float, |a, key: SharedString, v: f32| {
        let v = (v as f64 * 100.0).round() / 100.0;
        a.update_settings(|s| s[key.as_str()] = v.into());
        if key.as_str() == "white_noise_volume" {
            a.apply_noise();
        }
    });
    on!(on_set_string, |a, key: SharedString, v: SharedString| a.update_settings(|s| s[key.as_str()] = v.to_string().into()));
    on!(on_set_list, |a, key: SharedString, v: bool| a.update_settings(|s| s["visible_smart_lists"][key.as_str()] = v.into()));
    on!(on_set_index, |a, key: SharedString, i: i32| {
        let i = i.max(0) as i64;
        let value: serde_json::Value = match key.as_str() {
            "pomodoro_minutes" => (15 + i).into(),
            "short_break_minutes" => (1 + i).into(),
            "long_break_minutes" => (5 + i).into(),
            "long_break_after" => (2 + i).into(),
            "alarm_sound" => ALARMS.get(i as usize).map(|x| x.0).unwrap_or("bell").into(),
            "white_noise" => NOISES.get(i as usize).map(|x| x.0).unwrap_or("none").into(),
            "theme_mode" => ["dark", "light", "system"].get(i as usize).copied().unwrap_or("dark").into(),
            _ => return,
        };
        a.update_settings(|s| s[key.as_str()] = value);
        if key.as_str() == "white_noise" {
            a.apply_noise();
        }
    });
    on!(on_preview_alarm, |a| a.audio.chime(&a.data.settings.alarm_sound, a.data.settings.alarm_volume as f32));
    on!(on_rename_device, |a, name: SharedString| {
        if !name.trim().is_empty() {
            let _ = a.store.lock().unwrap().set_meta("device_name", name.trim());
            a.banner("Device name saved. It is shown to other computers after the app restarts.");
        }
    });
    on!(on_sync_now, |a| {
        let s = a.sync.clone();
        std::thread::spawn(move || {
            s.sync_all();
        });
        a.banner("Syncing…");
    });
    on!(on_open_pairing, |a| {
        a.sync.open_pairing();
        a.pair_open = true;
        a.ui().set_pair_mode(1);
        a.refresh_timer();
    });
    on!(on_start_join, |a| {
        a.sync.close_pairing();
        a.pair_open = false;
        a.join_error.clear();
        a.ui().set_pair_mode(2);
        a.refresh_settings();
    });
    on!(on_select_found, |a, id: SharedString| {
        a.selected_found = Some(id.to_string());
        a.ui().set_join_address(ss(""));
        a.refresh_settings();
    });
    on!(on_do_join, |a| {
        let ui = a.ui();
        let code = ui.get_join_code().to_string();
        let addr = ui.get_join_address().trim().to_string();
        let target = if !addr.is_empty() {
            let mut parts = addr.rsplitn(2, ':');
            let (p, h) = (parts.next().unwrap_or(""), parts.next());
            match h {
                Some(h) => p.parse::<u16>().ok().map(|p| (h.to_string(), p)),
                None => Some((addr.clone(), pomodoro_core::sync::DEFAULT_PORT)),
            }
        } else {
            a.selected_found.as_ref().and_then(|id| a.sync.discovered().into_iter().find(|d| &d.device_id == id)).and_then(|d| {
                let ip = d.addrs.iter().find(|ip| ip.is_ipv4()).or(d.addrs.first())?;
                Some((ip.to_string(), d.port))
            })
        };
        let Some((host, port)) = target else {
            a.join_error = "Choose a computer or type its address.".into();
            a.refresh_settings();
            return;
        };
        a.joining = true;
        a.join_error.clear();
        a.refresh_settings();
        let s = a.sync.clone();
        std::thread::spawn(move || {
            let r = s.join(&host, port, &code);
            let _ = slint::invoke_from_event_loop(move || {
                with_app(|a| {
                    a.joining = false;
                    match r {
                        Ok(name) => {
                            a.ui().set_pair_mode(0);
                            a.ui().set_join_code(ss(""));
                            a.banner(&format!("Paired with {name}."));
                        }
                        Err(e) => a.join_error = e,
                    }
                    a.refresh_settings();
                });
            });
        });
    });
    on!(on_unpair, |a, id: SharedString| {
        a.sync.unpair(&id);
        a.refresh_settings();
    });
    on!(on_upload_avatar, |a| {
        if let Some(p) = rfd::FileDialog::new().add_filter("Images", &["jpg", "jpeg", "png", "webp"]).pick_file() {
            if let Ok(img) = image::open(p) {
                let small = img.thumbnail(256, 256).to_rgb8();
                let mut buf = std::io::Cursor::new(vec![]);
                if image::codecs::jpeg::JpegEncoder::new_with_quality(&mut buf, 85).encode_image(&small).is_ok() {
                    let mut prof = a.data.profile.clone();
                    prof.avatar_jpeg_b64 = base64::engine::general_purpose::STANDARD.encode(buf.into_inner());
                    a.put(PROFILE, "profile", &prof);
                    a.after_write();
                }
            }
        }
    });
    on!(on_remove_avatar, |a| {
        let mut prof = a.data.profile.clone();
        prof.avatar_jpeg_b64.clear();
        a.put(PROFILE, "profile", &prof);
        a.after_write();
    });
    on!(on_save_profile, |a, name: SharedString, education: SharedString, degree: SharedString| {
        if name.trim().is_empty() {
            a.banner("Please enter your name.");
            return;
        }
        let first_run = a.data.profile.username.trim().is_empty() || a.onboarding_active;
        let mut prof = a.data.profile.clone();
        prof.username = name.trim().to_string();
        prof.education = education.to_string();
        prof.degree_name = degree.trim().to_string();
        a.put(PROFILE, "profile", &prof);
        if first_run {
            a.view = "calendar".into();
            a.onboarding_active = true; // continue with "Add your courses"
            a.ui().set_onboarding_step(2);
        }
        a.after_write();
        if !first_run {
            a.banner("Profile saved.");
        }
    });
    // Calendar: an item with a course opens in its course list, expanded; changes happen there.
    on!(on_cal_open, |a, id: SharedString| {
        let course = a.data.task(&id).and_then(|t| t.course_id.clone()).filter(|c| a.data.courses.iter().any(|x| x.id == *c));
        match course {
            Some(c) => {
                a.expanded.insert(id.to_string());
                a.view = format!("course:{c}");
                a.refresh();
            }
            None => a.open_editor(&id),
        }
    });
    on!(on_expand_task, |a, id: SharedString| {
        let id = id.to_string();
        if !a.expanded.remove(&id) {
            a.expanded.insert(id);
        }
        a.refresh();
    });
    on!(on_toggle_subtask, |a, id: SharedString, sid: SharedString| {
        if let Some(mut t) = a.data.task(&id).cloned() {
            if let Some(x) = t.subtasks.iter_mut().find(|x| x.id == sid.as_str()) {
                x.done = !x.done;
                if x.done && a.data.settings.play_completion_sound {
                    a.audio.chime("soft_chime", a.data.settings.alarm_volume as f32 * 0.6);
                }
            }
            a.put(TASKS, &id, &t);
            a.after_write();
        }
    });
    on!(on_drop_course, |a, index: i32, dy: f32| a.drop_course(index.max(0) as usize, dy));
    on!(on_editor_sub_toggle, |a, i: i32| {
        if let Some(x) = a.ed_subs.get_mut(i as usize) {
            x.done = !x.done;
        }
        a.refresh_ed_subs();
    });
    on!(on_editor_sub_remove, |a, i: i32| {
        if (i as usize) < a.ed_subs.len() {
            a.ed_subs.remove(i as usize);
        }
        a.refresh_ed_subs();
    });
    on!(on_editor_sub_add, |a, t: SharedString| {
        let t = t.trim();
        if !t.is_empty() {
            a.ed_subs.push(Subtask { id: uuid::Uuid::new_v4().to_string(), title: t.to_string(), done: false, due: None });
            a.refresh_ed_subs();
        }
    });
    on!(on_finish_onboarding, |a| {
        a.onboarding_active = false;
        a.view = "calendar".into();
        a.refresh();
    });
    on!(on_show_calendar, |a| {
        a.view = "calendar".into();
        a.refresh();
    });
    on!(on_copy_prompt, |a| {
        let ok = arboard::Clipboard::new().and_then(|mut c| c.set_text(pomodoro_core::syllabus::PROMPT_MD)).is_ok();
        let ui = a.ui();
        if ok {
            ui.set_prompt_copied(true);
            let weak = ui.as_weak();
            slint::Timer::single_shot(Duration::from_secs(2), move || {
                if let Some(ui) = weak.upgrade() {
                    ui.set_prompt_copied(false);
                }
            });
        } else {
            ui.set_import_error(ss("Couldn't copy to the clipboard. Use “Save as .md” instead."));
        }
    });
    on!(on_save_prompt, |a| {
        if let Some(p) = rfd::FileDialog::new().set_file_name("College Pomodoro syllabus prompt.md").add_filter("Markdown", &["md"]).save_file() {
            if let Err(e) = std::fs::write(&p, pomodoro_core::syllabus::PROMPT_MD) {
                a.ui().set_import_error(ss(format!("Couldn't save the prompt: {e}")));
            }
        }
    });
    on!(on_import_file, |a| {
        let Some(files) = rfd::FileDialog::new().add_filter("Syllabus JSON", &["json", "txt"]).pick_files() else { return };
        for f in files {
            match std::fs::read_to_string(&f) {
                Ok(text) => a.import_syllabus(&text),
                Err(e) => a.ui().set_import_error(ss(format!("Couldn't read {}: {e}", f.display()))),
            }
        }
    });
    on!(on_import_text, |a, text: SharedString| a.import_syllabus(&text));
    on!(on_cloud_connect, |a, which: SharedString| {
        use pomodoro_core::cloud::{gdrive_roots, icloud_root, Provider};
        a.cloud_error.clear();
        let (prov, found) = if which == "icloud" { (Provider::ICloud, icloud_root()) } else { (Provider::GDrive, gdrive_roots().into_iter().next()) };
        let root = found.or_else(|| {
            rfd::FileDialog::new()
                .set_title(if prov == Provider::ICloud { "Choose your iCloud Drive folder" } else { "Choose your Google Drive folder" })
                .pick_folder()
        });
        match root {
            Some(r) => {
                if let Err(e) = a.cloud.connect(prov, &r) {
                    a.cloud_error = e;
                }
            }
            None => {
                a.cloud_error = if prov == Provider::ICloud {
                    "iCloud for Windows wasn't found. Install it from the Microsoft Store, sign in and turn on iCloud Drive, then press Connect again.".into()
                } else {
                    "Google Drive for desktop wasn't found. Install it from google.com/drive/download, sign in, then press Connect again.".into()
                }
            }
        }
        a.refresh_settings();
    });
    on!(on_cloud_disconnect, |a| {
        a.cloud.disconnect();
        a.refresh_settings();
    });
    on!(on_cloud_change_folder, |a| {
        use pomodoro_core::cloud::Provider;
        if let Some(r) = rfd::FileDialog::new().set_title("Choose the folder to sync through (the same cloud folder on your other computer)").pick_folder() {
            let p = match a.cloud.provider() { Provider::None => Provider::Folder, p => p };
            if let Err(e) = a.cloud.connect(p, &r) {
                a.cloud_error = e;
            }
            a.refresh_settings();
        }
    });
    on!(on_cloud_sync_now, |a| {
        a.cloud.sync_now();
    });
    on!(on_open_profile, |a| {
        let ui = a.ui();
        ui.set_profile_degree_draft(ss(&a.data.profile.degree_name));
        ui.set_pseg_college(a.data.profile.education != "high_school");
        ui.set_avatar_menu_open(false);
        a.cloud_error.clear();
        ui.set_show_profile(true);
        a.refresh_settings();
    });
    on!(on_delete_data, |a| {
        let _ = a.store.lock().unwrap().delete_study_data();
        a.timer.active_task = None;
        a.after_write();
        a.banner("All study data deleted.");
    });
    on!(on_export_backup, |a| {
        let name = format!("College Pomodoro Backup {}.json", Local::now().date_naive());
        if let Some(p) = rfd::FileDialog::new().set_file_name(&name).add_filter("JSON", &["json"]).save_file() {
            let json = serde_json::to_string_pretty(&a.store.lock().unwrap().export_json()).unwrap();
            let msg = match std::fs::write(&p, json) {
                Ok(()) => format!("Backup saved to {}.", p.display()),
                Err(e) => format!("Backup failed: {e}"),
            };
            a.banner(&msg);
        }
    });
    on!(on_add_background, |a| {
        if let Some(p) = rfd::FileDialog::new().add_filter("Images", &["jpg", "jpeg", "png", "webp"]).pick_file() {
            if let Ok(img) = image::open(p) {
                let _ = std::fs::create_dir_all(a.backgrounds_dir());
                let id = uuid::Uuid::new_v4().to_string();
                let dest = a.backgrounds_dir().join(format!("{id}.jpg"));
                let rgb = img.thumbnail(2400, 2400).to_rgb8();
                if rgb.save(&dest).is_ok() {
                    a.load_custom();
                    a.update_settings(|s| s["selected_background_id"] = format!("custom:{id}").into());
                }
            }
        }
    });
    on!(on_remove_background, |a, id: SharedString| {
        if let Some(c) = a.custom.iter().find(|c| c.id == id.as_str()) {
            let _ = std::fs::remove_file(&c.path);
        }
        a.images.remove(id.as_str());
        if a.photo_cache.as_ref().is_some_and(|(p, _)| p == id.as_str()) { a.photo_cache = None; }
        a.load_custom();
        if a.data.settings.selected_background_id == id.as_str() {
            a.update_settings(|s| s["selected_background_id"] = "misty_lake".into());
        } else {
            a.refresh();
        }
    });
    on!(on_project_rename, |a, kind: i32, id: SharedString, name: SharedString| {
        if name.trim().is_empty() {
            return;
        }
        if kind == 0 {
            if let Some(mut s) = a.data.semesters.iter().find(|s| s.id == id.as_str()).cloned() {
                s.name = name.trim().into();
                a.put(SEMESTERS, &id, &s);
            }
        } else if let Some(mut c) = a.data.courses.iter().find(|c| c.id == id.as_str()).cloned() {
            c.name = name.trim().into();
            a.put(COURSES, &id, &c);
        }
        a.after_write();
    });
    on!(on_project_color, |a, _kind: i32, id: SharedString| {
        if let Some(mut c) = a.data.courses.iter().find(|c| c.id == id.as_str()).cloned() {
            let i = COURSE_COLORS.iter().position(|x| x.eq_ignore_ascii_case(&c.color_hex)).map(|i| (i + 1) % COURSE_COLORS.len()).unwrap_or(0);
            c.color_hex = COURSE_COLORS[i].into();
            a.put(COURSES, &id, &c);
            a.after_write();
        }
    });
    on!(on_project_visible, |a, id: SharedString, v: bool| {
        if let Some(mut c) = a.data.courses.iter().find(|c| c.id == id.as_str()).cloned() {
            c.is_visible = v;
            a.put(COURSES, &id, &c);
            a.after_write();
        }
    });
    on!(on_project_delete, |a, kind: i32, id: SharedString| {
        if kind == 0 {
            for c in a.data.courses.clone().iter().filter(|c| c.semester_id == id.as_str()) {
                a.delete_course(&c.id);
            }
            let _ = a.store.lock().unwrap().delete(SEMESTERS, &id);
        } else {
            a.delete_course(&id);
        }
        a.after_write();
    });
    ui.on_check_update(|| check_update(true));
    on!(on_install_update, |a| {
        let Some(rel) = a.update.clone() else { return };
        if !cfg!(windows) {
            a.ui().set_update_status(ss("Installing updates is only supported in the Windows build."));
            return;
        }
        a.ui().set_update_busy(true);
        a.ui().set_update_status(ss(format!("Downloading version {}…", rel.version)));
        std::thread::spawn(move || {
            // Progress in Settings → About (updated at most ~4 times a second).
            let version = rel.version.clone();
            let mut last = std::time::Instant::now();
            let mut progress = |got: u64, total: Option<u64>| {
                if last.elapsed().as_millis() < 250 { return; }
                last = std::time::Instant::now();
                let mb = |b: u64| b as f64 / 1_048_576.0;
                let text = match total {
                    Some(t) if t > 0 => format!("Downloading version {version}… {:.1} of {:.1} MB ({}%)", mb(got), mb(t), got * 100 / t),
                    _ => format!("Downloading version {version}… {:.1} MB", mb(got)),
                };
                let _ = slint::invoke_from_event_loop(move || with_app(|a| a.ui().set_update_status(ss(text))));
            };
            let r = pomodoro_core::updater::install_windows(&rel, &mut progress);
            let _ = slint::invoke_from_event_loop(move || match r {
                Ok(()) => {
                    // The new version is already starting; close this one.
                    std::process::exit(0);
                }
                Err(e) => with_app(|a| {
                    a.ui().set_update_busy(false);
                    a.ui().set_update_status(ss(e));
                }),
            });
        });
    });
    on!(on_shortcut, |a, key: SharedString, ctrl: bool, shift: bool| {
        let ui = a.ui();
        match (key.as_str(), ctrl, shift) {
            ("Enter", true, false) => {
                if a.timer.status == 1 { a.pause() } else { a.start() }
            }
            ("Enter", true, true) => a.complete(),
            ("1", true, _) => { a.view = "today".into(); a.refresh(); }
            ("2", true, _) => { a.view = "calendar".into(); a.refresh(); }
            ("3", true, _) => { a.view = "focus".into(); a.refresh(); }
            ("s" | "S", true, true) => { let s = a.sync.clone(); std::thread::spawn(move || { s.sync_all(); }); }
            (",", true, _) => { ui.set_show_settings(true); a.refresh_settings(); }
            ("u" | "U", true, false) => check_update(true),
            ("F11", _, _) => { let w = ui.window(); w.set_fullscreen(!w.is_fullscreen()); }
            _ => {}
        }
    });

    // Re-render the scene gallery when the Appearance tab opens (thumbnails are lazy).
    // Backdrop animation (up to 60 fps while animating; idle at rest).
    wake_anim();
    {
        // Covered windows draw nothing; a resize or showing again redraws at once.
        use slint::winit_030::{winit::event::WindowEvent, EventResult, WinitWindowAccessor};
        ui.window().on_winit_window_event(|_, ev| {
            match ev {
                WindowEvent::Occluded(o) => {
                    OCCLUDED.with(|c| c.set(*o));
                    if !*o { wake_anim(); }
                }
                WindowEvent::Resized(_) | WindowEvent::ScaleFactorChanged { .. } | WindowEvent::Focused(true) => wake_anim(),
                _ => {}
            }
            EventResult::Propagate
        });
    }
    let weak = ui.as_weak();
    let mut last_tab = (false, -1);
    let timer = slint::Timer::default();
    timer.start(slint::TimerMode::Repeated, Duration::from_millis(250), move || {
        with_app(|a| a.tick());
        // Restart the backdrop loop if something needs drawing (timer running, new background or size, shown again).
        with_app(|a| a.check_anim());
        if let Some(ui) = weak.upgrade() {
            let tab = (ui.get_show_settings(), ui.get_settings_tab());
            if tab != last_tab {
                last_tab = tab;
                // Leaving the Appearance tab (or closing Settings) frees the background thumbnails.
                with_app(|a| { if tab != (true, 4) { a.release_thumbs(); } a.refresh_settings(); });
            }
        }
        if let Some(id) = tray_poll() {
            match id.as_str() {
                "toggle" => with_app(|a| if a.timer.status == 1 { a.pause() } else { a.start() }),
                "show" => {
                    if let Some(ui) = weak.upgrade() {
                        let _ = ui.show();
                    }
                }
                "quit" => {
                    let _ = slint::quit_event_loop();
                }
                _ => {}
            }
        }
    });

    // Developer aid: CPOMO_START_TIMER=1 opens the Focus screen and starts the timer (CPU measurements).
    if std::env::var_os("CPOMO_START_TIMER").is_some() {
        slint::Timer::single_shot(Duration::from_secs(1), || with_app(|a| { a.view = "focus".into(); a.refresh(); a.start(); }));
    }

    // Developer aid: CPOMO_SNAPSHOT_DIR=<dir> saves PNGs of each main screen, then quits.
    let _snap_timer = std::env::var("CPOMO_SNAPSHOT_DIR").ok().map(|dir| {
        let weak = ui.as_weak();
        let steps = ["calendar", "week", "menu", "menu2", "editor", "color", "today", "focus", "taskmenu", "modemenu", "focusmode", "profile", "settings:1", "settings:4", "settings:5", "import", "onboard:0", "onboard:1", "onboard:2", "onboard:3"];
        let mut i = 0usize;
        let t = slint::Timer::default();
        t.start(slint::TimerMode::Repeated, Duration::from_millis(1500), move || {
            let Some(ui) = weak.upgrade() else { return };
            if i > 0 {
                if let Ok(buf) = ui.window().take_snapshot() {
                    let name = steps[i - 1].replace(':', "-");
                    let _ = image::save_buffer(format!("{dir}/{name}.png"), buf.as_bytes(), buf.width(), buf.height(), image::ColorType::Rgba8);
                }
            }
            if i >= steps.len() {
                let _ = slint::quit_event_loop();
                return;
            }
            let step = steps[i];
            with_app(|a| {
                a.ui().set_show_profile(false);
                a.ui().set_show_import(false);
                if step != "editor" { a.ui().set_show_editor(false); }
                if step != "taskmenu" && step != "modemenu" { a.ui().set_test_menu(0); }
                if step != "color" { a.ui().set_show_course_color(false); }
                if !step.starts_with("menu") { a.ui().set_menu_open(false); }
                if let Some(n) = step.strip_prefix("onboard:") {
                    a.ui().set_show_settings(false);
                    a.onboarding_active = true;
                    a.ui().set_onboarding_step(n.parse().unwrap());
                    a.refresh();
                } else if step == "menu" || step == "menu2" {
                    if let Some(c) = a.data.courses.first().cloned() {
                        a.menu_pos = (160.0, 520.0);
                        a.open_menu("course", &format!("course:{}", c.id));
                        if step == "menu2" { a.menu_picked(&format!("course:{}", c.id), 0); }
                    }
                } else if step == "color" {
                    a.ui().set_show_settings(false);
                    if let Some(c) = a.data.courses.first().cloned() {
                        let ui = a.ui();
                        ui.set_color_course_id(ss(&c.id));
                        ui.set_color_course_name(ss(&c.name));
                        ui.set_color_course_current(hexcol("#5B9BD5"));
                        ui.set_color_more(true);
                        ui.set_show_course_color(true);
                    }
                } else if step == "week" || step == "editor" {
                    a.ui().set_show_settings(false);
                    if let Some(t) = a.data.tasks.iter().find(|t| !t.subtasks.is_empty()).cloned() {
                        a.view = format!("course:{}", t.course_id.clone().unwrap_or_default());
                        a.expanded.insert(t.id.clone());
                        a.refresh();
                        if step == "editor" { a.open_editor(&t.id); } else { a.ui().set_show_editor(false); }
                    }
                } else if step == "taskmenu" || step == "modemenu" {
                    a.ui().set_test_menu(if step == "taskmenu" { 1 } else { 2 });
                } else if step == "focusmode" {
                    a.ui().set_show_settings(false);
                    a.view = "focus".into();
                    a.refresh();
                    a.ui().set_focus_mode(true);
                } else if step == "import" {
                    a.ui().set_show_settings(false);
                    a.ui().set_show_import(true);
                } else if step == "profile" {
                    a.ui().set_profile_degree_draft(ss(&a.data.profile.degree_name));
                    a.ui().set_show_profile(true);
                    a.refresh_settings();
                } else if let Some(tab) = step.strip_prefix("settings:") {
                    a.ui().set_settings_tab(tab.parse().unwrap());
                    a.ui().set_show_settings(true);
                    a.refresh_settings();
                } else {
                    a.ui().set_show_settings(false);
                    a.view = step.into();
                    if step == "focus" { a.focus_on(&a.data.list("today", "").first().map(|t| t.id.clone()).unwrap_or_default(), true); }
                    a.refresh();
                }
            });
            i += 1;
        });
        t
    });

    ui.run()
}
