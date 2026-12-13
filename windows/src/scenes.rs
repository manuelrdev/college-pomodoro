//! Procedural focus backgrounds (shared/scenes.json) rendered with tiny-skia.
use std::sync::{atomic::{AtomicUsize, Ordering}, Condvar, Mutex, OnceLock};
use crate::theme::Rgb;
use serde::Deserialize;
use std::f64::consts::PI;
use tiny_skia::*;

pub const SCENES_JSON: &str = include_str!("../../shared/scenes.json");

#[derive(Deserialize, Clone, Debug)]
pub struct Preset {
    pub id: String,
    pub name: String,
    pub seed: String,
}
#[derive(Deserialize, Clone, Debug)]
pub struct Sun {
    pub x: f64,
    pub y: f64,
    pub r: f64,
    pub color: String,
    pub glow: f64,
    pub stripes: Option<u32>,
    pub stripe_color: Option<String>,
}
#[derive(Deserialize, Clone, Debug)]
pub struct Nebula { pub x: f64, pub y: f64, pub r: f64, pub alpha: f64, pub color: String }
#[derive(Deserialize, Clone, Debug)]
pub struct Crater { pub dx: f64, pub dy: f64, pub r: f64 }
#[derive(Deserialize, Clone, Debug)]
pub struct Planet { pub x: f64, pub y: f64, pub r: f64, pub colors: Vec<String>, pub ring: Option<String>, pub shade: Option<f64>, pub craters: Option<Vec<Crater>> }
#[derive(Deserialize, Clone, Debug)]
pub struct Meteor { pub x: f64, pub y: f64, pub len: f64, pub angle: f64, pub width: f64, pub color: String }
#[derive(Deserialize, Clone, Debug)]
pub struct Ray { pub x: f64, pub w: f64, pub alpha: f64 }
#[derive(Deserialize, Clone, Debug)]
pub struct Fish { pub x: f64, pub y: f64, pub s: f64, pub color: String, pub dir: f64 }
#[derive(Deserialize, Clone, Debug)]
pub struct Grid { pub horizon: f64, pub floor: Vec<String>, pub color: String, pub alpha: f64 }
#[derive(Deserialize, Clone, Debug)]
pub struct Block { pub x: f64, pub y: f64, pub w: f64, pub h: f64, pub color: String }
#[derive(Deserialize, Clone, Debug)]
pub struct Coin { pub x: f64, pub y: f64, pub r: f64, pub color: String }
#[derive(Deserialize, Clone, Debug)]
pub struct Ufo { pub x: f64, pub y: f64, pub w: f64, pub color: String, pub beam: bool }
#[derive(Deserialize, Clone, Debug)]
pub struct Alien { pub x: f64, pub y: f64, pub s: f64, pub color: String }
#[derive(Deserialize, Clone, Debug)]
pub struct Ribbon { pub y: f64, pub h: f64, pub amp: f64, pub freq: f64, pub phase: f64, pub alpha: f64, pub colors: Vec<String> }
#[derive(Deserialize, Clone, Debug)]
pub struct Shape { pub points: Vec<[f64; 2]>, pub color: String, pub alpha: Option<f64>, pub back: Option<bool>,
    pub slide: Option<f64>, pub sweep: Option<f64>, pub flicker: Option<bool>, pub bob: Option<f64>, pub bob_phase: Option<f64> }

#[derive(Deserialize, Clone, Debug)]
pub struct Disc { pub x: f64, pub y: f64, pub r: f64, pub color: String, pub alpha: Option<f64>, pub stroke: Option<f64>, pub glow: Option<f64>, pub fill: Option<bool>, pub back: Option<bool>,
    pub slide: Option<f64>, pub bob: Option<f64>, pub bob_phase: Option<f64> }
impl Disc { fn moves(&self) -> bool { self.slide.is_some() || self.bob.is_some() } }
#[derive(Deserialize, Clone, Debug)]
pub struct Line { pub points: Vec<[f64; 2]>, pub color: String, pub alpha: Option<f64>, pub width: f64, pub back: Option<bool>,
    pub sway: Option<f64>, pub bob: Option<f64>, pub bob_phase: Option<f64>, pub flow: Option<bool> }

#[derive(Deserialize, Clone, Debug)]
pub struct Wave { pub y: f64, pub amp: f64, pub freq: f64, pub phase: f64, pub width: f64, pub color: String, pub alpha: Option<f64>, pub glow: Option<bool> }
#[derive(Deserialize, Clone, Debug)]
pub struct FlatGrid { pub step: f64, pub alpha: f64, pub color: String }
#[derive(Deserialize, Clone, Debug)]
pub struct City { pub base: f64, pub hmin: f64, pub hmax: f64, pub wmin: f64, pub wmax: f64, pub lit: f64, pub seed: f64, pub color: String, pub light: String, pub back: Option<bool> }
#[derive(Deserialize, Clone, Debug)]
pub struct Dots { pub count: u32, pub x0: f64, pub x1: f64, pub y0: f64, pub y1: f64, pub rmin: f64, pub rmax: f64, pub alpha: f64, pub seed: f64, pub color: String, pub glow: Option<f64>, pub shape: Option<String>, pub motion: Option<String> }
#[derive(Deserialize, Clone, Debug)]
pub struct Streaks { pub count: u32, pub x0: f64, pub x1: f64, pub y0: f64, pub y1: f64, pub len: f64, pub angle: f64, pub width: f64, pub alpha: f64, pub seed: f64, pub color: String }
#[derive(Deserialize, Clone, Debug)]
pub struct Ridge {
    pub color: String,
    pub base: f64,
    pub amp: f64,
    pub freq: f64,
    pub phase: f64,
    pub pine: f64,
}
#[derive(Deserialize, Clone, Debug)]
pub struct Water {
    pub y: f64,
    pub top: String,
    pub bottom: String,
}
#[derive(Deserialize, Clone, Debug)]
pub struct Mist {
    pub y: f64,
    pub h: f64,
    pub alpha: f64,
    pub color: String,
}
#[derive(Deserialize, Clone, Debug)]
pub struct Scene {
    pub id: String,
    pub name: String,
    pub seed: String,
    pub sky: Vec<String>,
    pub stars: bool,
    pub sun: Option<Sun>,
    pub ridges: Vec<Ridge>,
    pub water: Option<Water>,
    pub mist: Vec<Mist>,
    // Optional layers (see the comment at the top of shared/scenes.json).
    #[serde(default)] pub star_count: Option<u32>,
    #[serde(default)] pub star_band: Option<f64>,
    #[serde(default)] pub nebulae: Vec<Nebula>,
    #[serde(default)] pub planets: Vec<Planet>,
    #[serde(default)] pub meteors: Vec<Meteor>,
    #[serde(default)] pub rays: Vec<Ray>,
    #[serde(default)] pub bubbles: Option<u32>,
    #[serde(default)] pub fish: Vec<Fish>,
    #[serde(default)] pub grid: Option<Grid>,
    #[serde(default)] pub blocks: Vec<Block>,
    #[serde(default)] pub coins: Vec<Coin>,
    #[serde(default)] pub ufos: Vec<Ufo>,
    #[serde(default)] pub aliens: Vec<Alien>,
    /// Pixel-art: drawn at 1/pixel of the width (pixel = block size at 1600 px wide), scaled up without smoothing.
    #[serde(default)] pub pixel: Option<u32>,
    /// Group shown in the background picker.
    #[serde(default)] pub category: Option<String>,
    #[serde(default)] pub ribbons: Vec<Ribbon>,
    #[serde(default)] pub shapes: Vec<Shape>,
    #[serde(default)] pub circles: Vec<Disc>,
    #[serde(default)] pub lines: Vec<Line>,
    #[serde(default)] pub waves: Vec<Wave>,
    #[serde(default)] pub flat_grid: Option<FlatGrid>,
    #[serde(default)] pub city: Vec<City>,
    #[serde(default)] pub dots: Vec<Dots>,
    #[serde(default)] pub streaks: Vec<Streaks>,
    /// Oscilloscope sweep: a bright vertical scan line in this colour.
    #[serde(default)] pub scan: Option<String>,
}
#[derive(Deserialize)]
struct File {
    presets: Vec<Preset>,
    scenes: Vec<Scene>,
    #[serde(default)]
    categories: Vec<String>,
}

/// The scene file, parsed once on first use (parsing it is far too slow to do per frame).
fn file() -> &'static File {
    static FILE: std::sync::OnceLock<File> = std::sync::OnceLock::new();
    FILE.get_or_init(|| serde_json::from_str::<File>(SCENES_JSON).unwrap())
}

/// Picker groups, in display order.
pub fn categories() -> &'static [String] {
    &file().categories
}

pub fn presets() -> &'static [Preset] {
    &file().presets
}
pub fn scenes() -> &'static [Scene] {
    &file().scenes
}
/// The scene with this id (built-in scenes only).
pub fn scene(id: &str) -> Option<&'static Scene> {
    scenes().iter().find(|s| s.id == id)
}

pub fn ridge_y(r: &Ridge, x: f64) -> f64 {
    let w = 2.0 * PI * r.freq * x;
    r.base
        - r.amp
            * (0.55 * (w + r.phase).sin()
                + 0.30 * (w * 2.7 + 1.7 * r.phase).sin()
                + 0.15 * (w * 6.3 + 2.3 * r.phase).sin())
}

pub fn hash(i: f64, p: f64) -> f64 {
    let v = ((i * 12.9898 + p * 78.233).sin() * 43758.5453).abs();
    v - v.floor()
}

fn col(hex: &str, a: f64) -> Color {
    let c = Rgb::from_hex(hex).unwrap_or(Rgb(128, 128, 128));
    Color::from_rgba8(c.0, c.1, c.2, (a.clamp(0.0, 1.0) * 255.0) as u8)
}

fn vgrad(y0: f32, y1: f32, stops: Vec<GradientStop>) -> Shader<'static> {
    LinearGradient::new(Point::from_xy(0.0, y0), Point::from_xy(0.0, y1), stops, SpreadMode::Pad, Transform::identity())
        .unwrap_or(Shader::SolidColor(Color::BLACK))
}

fn stops(colors: &[String]) -> Vec<GradientStop> {
    let n = colors.len().max(2) - 1;
    colors.iter().enumerate().map(|(i, c)| GradientStop::new(i as f32 / n as f32, col(c, 1.0))).collect()
}

fn fill(pm: &mut PixmapMut, path: Option<Path>, color: Color) {
    if let Some(p) = path {
        let paint = Paint { shader: Shader::SolidColor(color), anti_alias: true, ..Default::default() };
        pm.fill_path(&p, &paint, FillRule::Winding, tf(), None);
    }
}
fn oval(x: f32, y: f32, w: f32, h: f32) -> Option<Path> {
    Rect::from_xywh(x, y, w.max(0.1), h.max(0.1)).and_then(PathBuilder::from_oval)
}
fn poly(pts: &[(f32, f32)]) -> Option<Path> {
    let mut pb = PathBuilder::new();
    pb.move_to(pts[0].0, pts[0].1);
    for p in &pts[1..] { pb.line_to(p.0, p.1); }
    pb.close();
    pb.finish()
}
fn radial(pm: &mut PixmapMut, cx: f32, cy: f32, r: f32, st: Vec<GradientStop>, clip: Option<&Path>) {
    // Sub-pixel glows trip tiny-skia's hairline rasterizer; one pixel is the smallest we draw.
    let r = r.max(1.0);
    if let Some(g) = RadialGradient::new(Point::from_xy(cx, cy), Point::from_xy(cx, cy), r.max(0.5), st, SpreadMode::Pad, Transform::identity()) {
        let paint = Paint { shader: g, anti_alias: true, ..Default::default() };
        match clip {
            Some(p) => pm.fill_path(p, &paint, FillRule::Winding, tf(), None),
            None => { if let Some(r) = Rect::from_xywh(cx - r, cy - r, 2.0 * r, 2.0 * r) { pm.fill_rect(r, &paint, tf(), None) } }
        }
    }
}
fn stroke(pm: &mut PixmapMut, path: Option<Path>, color: Color, width: f32) {
    if let Some(p) = path {
        let paint = Paint { shader: Shader::SolidColor(color), anti_alias: true, ..Default::default() };
        let st = Stroke { width, ..Default::default() };
        pm.stroke_path(&p, &paint, &st, tf(), None);
    }
}

// ---- Rendering (same maths as macos/Sources/PomodoroCore/Scenes.swift)

/// Animation state shared by both apps.
/// - `t`: seconds, always advancing while animating: the phase of every sway, bob, twinkle and flicker.
/// - `tp`: travel time, advancing at the eased intensity: rain, snow, fish, the train and meteors slow
///   to a stop instead of jumping.
/// - `k`: eased intensity 0…1. Every sway/bob/flicker amplitude is multiplied by it, so on pause
///   everything glides back to its calm rest pose (the picture at `k = 0`).
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Anim { pub t: f64, pub tp: f64, pub k: f64 }

impl Anim {
    pub const REST: Anim = Anim { t: 0.0, tp: 0.0, k: 0.0 };
    /// Advance one frame of `dt` seconds; `k` eases toward 1 while the timer runs, 0 otherwise.
    pub fn step(&mut self, dt: f64, running: bool) {
        let dt = dt.clamp(0.0, 0.1);
        let target = if running { 1.0 } else { 0.0 };
        self.k += (target - self.k) * (1.0 - (-2.4 * dt).exp());
        if !running && self.k < 0.001 { self.k = 0.0; }
        if running && self.k > 0.999 { self.k = 1.0; }
        self.t += dt;
        self.tp += dt * self.k;
    }
}

/// The size a scene is drawn at for a `w`×`h` view: pixel-art scenes are drawn with one pixel per block
/// (block = max(2, round(pixel × w / 1600))) and must be shown scaled up without smoothing.
pub fn draw_size(scene: Option<&Scene>, w: u32, h: u32) -> (u32, u32) {
    match scene.and_then(|s| s.pixel).filter(|p| *p > 1) {
        Some(px) => {
            let block = ((px as f64 * w as f64 / 1600.0).round() as u32).max(2);
            ((w / block).max(1), (h / block).max(1))
        }
        None => (w.max(1), h.max(1)),
    }
}

thread_local! { static OFFSET: std::cell::Cell<f32> = const { std::cell::Cell::new(0.0) }; }
/// Drawing transform: a frame is drawn in horizontal strips in parallel, each shifted up by its top edge.
fn tf() -> Transform { Transform::from_translate(0.0, -OFFSET.with(|o| o.get())) }

/// Draws into a premultiplied RGBA pixmap, split into horizontal strips drawn in parallel on all cores.
fn paint(w: u32, h: u32, body: impl Fn(&mut PixmapMut, f32, f32) + Sync) -> Pixmap {
    let (w, h) = (w.max(1), h.max(1));
    let mut pm = Pixmap::new(w, h).unwrap();
    paint_into(pm.data_mut(), w, h, 0, body);
    pm
}

/// Clears `data` (premultiplied RGBA, `w`×`h`) and draws `body` into it in horizontal strips, in
/// parallel on a fixed pool of worker threads (no threads are created per frame, and idle workers sleep
/// instead of spinning). Each strip clips to itself, so the work divides.
/// `strips`: how many strips to split the frame into (0 = twice the worker count). Every strip walks the
/// whole scene (clipped to itself), so more strips finish sooner but cost more CPU in total.
fn paint_into(data: &mut [u8], w: u32, h: u32, strips: usize, body: impl Fn(&mut PixmapMut, f32, f32) + Sync) {
    let pool = StripPool::get();
    let want = if strips == 0 { pool.threads * 2 } else { strips };
    let bands = if h < 128 { 1 } else { ((h / 48) as usize).clamp(1, want.max(1)) };
    let band_h = (h as usize).div_ceil(bands);
    let row = w as usize * 4;
    let (wf, hf) = (w as f32, h as f32);
    let len = data.len();
    let base = data.as_mut_ptr() as usize;
    let bands = len.div_ceil(band_h * row).max(1);
    pool.run(bands, &|b| {
        let start = b * band_h * row;
        let end = (start + band_h * row).min(len);
        // SAFETY: every band index is handed out exactly once and the bands do not overlap; `run`
        // returns only after every band is finished, while `data` is still mutably borrowed here.
        let chunk = unsafe { std::slice::from_raw_parts_mut((base as *mut u8).add(start), end - start) };
        chunk.fill(0);
        let bh = (chunk.len() / row) as u32;
        OFFSET.with(|o| o.set((b * band_h) as f32));
        if let Some(mut p) = PixmapMut::from_bytes(chunk, w, bh) { body(&mut p, wf, hf); }
        OFFSET.with(|o| o.set(0.0));
    });
}

/// A fixed set of worker threads that run the strips of one frame at a time.
struct StripPool {
    threads: usize,
    /// One frame at a time (the frame, back-layer and thumbnail threads all draw through here).
    run_lock: Mutex<()>,
    state: Mutex<PoolJob>,
    wake: Condvar,
    finished: Condvar,
}

#[derive(Default)]
struct PoolJob {
    generation: u64,
    /// The current job's task, with its lifetime erased (valid until `active` drops to 0).
    task: Option<(usize, usize)>,
    count: usize,
    /// Workers still busy with the current job.
    active: usize,
}

static NEXT_BAND: AtomicUsize = AtomicUsize::new(0);

impl StripPool {
    fn get() -> &'static StripPool {
        static POOL: OnceLock<StripPool> = OnceLock::new();
        POOL.get_or_init(|| {
            let threads = std::thread::available_parallelism().map(|n| n.get()).unwrap_or(4).clamp(1, 16);
            let pool = StripPool { threads, run_lock: Mutex::new(()), state: Mutex::new(PoolJob::default()), wake: Condvar::new(), finished: Condvar::new() };
            for i in 1..threads {
                let _ = std::thread::Builder::new().name(format!("strips-{i}")).spawn(|| StripPool::get().worker());
            }
            pool
        })
    }

    fn worker(&self) {
        let mut seen = 0u64;
        loop {
            let (task, count) = {
                let mut st = self.state.lock().unwrap();
                while st.generation == seen { st = self.wake.wait(st).unwrap(); }
                seen = st.generation;
                match st.task { Some(t) => (t, st.count), None => continue }
            };
            // SAFETY: `run` keeps the closure alive until this worker reports back below.
            let f: &(dyn Fn(usize) + Sync) = unsafe { std::mem::transmute::<(usize, usize), &(dyn Fn(usize) + Sync)>(task) };
            let _ = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| Self::drain(f, count)));
            let mut st = self.state.lock().unwrap();
            st.active -= 1;
            if st.active == 0 { self.finished.notify_all(); }
        }
    }

    fn drain(f: &(dyn Fn(usize) + Sync), count: usize) {
        loop {
            let i = NEXT_BAND.fetch_add(1, Ordering::SeqCst);
            if i >= count { break; }
            f(i);
        }
    }

    /// Calls `f(0..count)` spread over all workers and this thread; returns when all are done.
    fn run(&self, count: usize, f: &(dyn Fn(usize) + Sync)) {
        let _one = self.run_lock.lock().unwrap_or_else(|e| e.into_inner());
        if count <= 1 || self.threads == 1 {
            for i in 0..count { f(i); }
            return;
        }
        NEXT_BAND.store(0, Ordering::SeqCst);
        {
            let mut st = self.state.lock().unwrap();
            // SAFETY: the reference is only used by workers until `active` is back to 0, which is
            // awaited below before `f` goes out of scope.
            st.task = Some(unsafe { std::mem::transmute::<&(dyn Fn(usize) + Sync), (usize, usize)>(f) });
            st.count = count;
            st.active = self.threads - 1;
            st.generation += 1;
        }
        self.wake.notify_all();
        Self::drain(f, count);
        let mut st = self.state.lock().unwrap();
        while st.active > 0 { st = self.finished.wait(st).unwrap(); }
        st.task = None;
    }
}

/// The front layer at `a` drawn straight into `data` (premultiplied RGBA at `draw_size`; motes when
/// `scene` is None): the caller's buffer is reused, so no frame-sized allocation per frame.
pub fn render_front_into(scene: Option<&Scene>, a: Anim, data: &mut [u8], w: u32, h: u32, strips: usize) {
    match scene {
        Some(s) => paint_into(data, w, h, strips, |pm, wf, hf| draw_front(pm, s, a, wf, hf)),
        None => paint_into(data, w, h, strips, |pm, wf, hf| draw_motes(pm, a, wf, hf)),
    }
}

/// Strip counts the frame loop chooses between: (fewest, most).
pub fn strip_range() -> (usize, usize) {
    let t = StripPool::get().threads;
    ((t / 2).max(2), t * 2)
}

/// Whole scene at rest, `w`×`h` (thumbnails and previews; pixel art upscaled without smoothing).
pub fn render(scene: &Scene, w: u32, h: u32) -> Pixmap {
    let (sw, sh) = draw_size(Some(scene), w, h);
    let small = paint(sw, sh, |pm, wf, hf| { draw_back(pm, scene, wf, hf); draw_front(pm, scene, Anim::REST, wf, hf); });
    if (sw, sh) == (w, h) { return small; }
    let mut pm = Pixmap::new(w, h).unwrap();
    let pp = PixmapPaint { quality: FilterQuality::Nearest, ..Default::default() };
    pm.draw_pixmap(0, 0, small.as_ref(), &pp, Transform::from_scale(w as f32 / sw as f32, h as f32 / sh as f32), None);
    pm
}

/// The part that never moves (sky, nebulae, stars, sun, the retro floor): drawn once per window size.
/// Comes back at `draw_size` (small for pixel art).
pub fn render_back(scene: &Scene, w: u32, h: u32) -> Pixmap {
    let (w, h) = draw_size(Some(scene), w, h);
    paint(w, h, |pm, wf, hf| draw_back(pm, scene, wf, hf))
}

/// Everything in front of the back layer at animation state `a`, transparent where the back shows:
/// redrawn every frame while animating. Comes back at `draw_size` (small for pixel art).
pub fn render_front(scene: &Scene, a: Anim, w: u32, h: u32) -> Pixmap {
    let (w, h) = draw_size(Some(scene), w, h);
    paint(w, h, |pm, wf, hf| draw_front(pm, scene, a, wf, hf))
}

/// Floating light motes for photo backgrounds (no scene data), fading in with `a.k`.
pub fn render_motes(a: Anim, w: u32, h: u32) -> Pixmap {
    paint(w, h, |pm, wf, hf| draw_motes(pm, a, wf, hf))
}

fn rect_fill(pm: &mut PixmapMut, x: f32, y: f32, w: f32, h: f32, shader: Shader) {
    if let Some(r) = Rect::from_xywh(x, y, w, h) {
        pm.fill_rect(r, &Paint { shader, anti_alias: true, ..Default::default() }, tf(), None);
    }
}

/// Back layer: sky, nebulae, stars, sun, retro floor.
fn draw_back(pm: &mut PixmapMut, scene: &Scene, wf: f32, hf: f32) {
    rect_fill(pm, 0.0, 0.0, wf, hf, vgrad(0.0, hf, stops(&scene.sky)));
    for nb in &scene.nebulae {
        radial(pm, nb.x as f32 * wf, nb.y as f32 * hf, nb.r as f32 * wf,
            vec![GradientStop::new(0.0, col(&nb.color, nb.alpha)), GradientStop::new(1.0, col(&nb.color, 0.0))], None);
    }
    if scene.stars {
        let band = scene.star_band.unwrap_or(0.55) as f32;
        for i in 0..scene.star_count.unwrap_or(140) {
            let d = i as f64;
            let (x, y) = (hash(d, 1.0) as f32 * wf, hash(d, 2.0) as f32 * hf * band);
            let r = ((0.6 + hash(d, 3.0) * 1.2) as f32 * (wf / 1600.0)).max(0.5);
            fill(pm, PathBuilder::from_circle(x, y, r), col("#FFFFFF", 0.35 + hash(d, 4.0) * 0.5));
        }
    }
    if let Some(sun) = &scene.sun {
        let (cx, cy, r) = (sun.x as f32 * wf, sun.y as f32 * hf, sun.r as f32 * wf);
        radial(pm, cx, cy, r * 6.0, vec![GradientStop::new(0.0, col(&sun.color, sun.glow)), GradientStop::new(1.0, col(&sun.color, 0.0))], None);
        draw_sun_disc(pm, sun, 0.0, wf, hf, None);
    }
    if let Some(g) = &scene.grid { draw_grid(pm, g, wf, hf, false); }
    if let Some(g) = &scene.flat_grid {
        let step = g.step as f32 * wf;
        let mut pb = PathBuilder::new();
        let mut x = 0.0;
        while x <= wf { pb.move_to(x, 0.0); pb.line_to(x, hf); x += step; }
        let mut y = 0.0;
        while y <= hf { pb.move_to(0.0, y); pb.line_to(wf, y); y += step; }
        stroke(pm, pb.finish(), col(&g.color, g.alpha), (wf / 1200.0).max(1.0));
    }
}

/// Sun / moon disc; retro suns get stripes that scroll down by `scroll` (0…1 of a stripe step).
/// `max_y` cuts the disc off (at the retro horizon) when redrawn over the floor.
fn draw_sun_disc(pm: &mut PixmapMut, sun: &Sun, scroll: f64, wf: f32, hf: f32, max_y: Option<f32>) {
    let (cx, cy, r) = (sun.x as f32 * wf, sun.y as f32 * hf, sun.r as f32 * wf);
    let Some(disc) = PathBuilder::from_circle(cx, cy, r.max(0.5)) else { return };
    let mut mask = Mask::new(pm.width(), pm.height()).unwrap();
    mask.fill_path(&disc, FillRule::Winding, true, tf());
    if let Some(my) = max_y {
        if let Some(rc) = Rect::from_xywh(0.0, my, wf, hf) {
            let mut below = Mask::new(pm.width(), pm.height()).unwrap();
            below.fill_path(&PathBuilder::from_rect(rc), FillRule::Winding, false, tf());
            // keep only the part above the horizon
            let (m, b) = (mask.data_mut(), below.data());
            for (mv, bv) in m.iter_mut().zip(b.iter()) { *mv = ((*mv as u16 * (255 - *bv as u16)) / 255) as u8; }
        }
    }
    let solid = |c: Color| Paint { shader: Shader::SolidColor(c), anti_alias: true, ..Default::default() };
    if let Some(rc) = Rect::from_xywh(cx - r, cy - r, 2.0 * r, 2.0 * r) {
        pm.fill_rect(rc, &solid(col(&sun.color, 1.0)), tf(), Some(&mask));
    }
    if let (Some(n), Some(sc)) = (sun.stripes.filter(|n| *n > 0), &sun.stripe_color) {
        for k in 0..=n {
            let t = (k as f64 + scroll) as f32 / n as f32;
            if t > 1.0 { continue; }
            let yy = cy + r * (0.1 + 0.85 * t);
            let hh = r * 0.04 * (1.0 + 2.0 * t);
            if let Some(rc) = Rect::from_xywh(cx - r, yy, 2.0 * r, hh.max(0.1)) {
                pm.fill_rect(rc, &solid(col(sc, 1.0)), tf(), Some(&mask));
            }
        }
    }
}

fn frac(v: f64) -> f64 {
    v - v.floor()
}

fn hline_glow(pm: &mut PixmapMut, x: f32, y: f32, len: f32, h: f32, color: &str, a: f64) {
    if let (Some(r), Some(g)) = (
        Rect::from_xywh(x, y, len.max(1.0), h),
        LinearGradient::new(Point::from_xy(x, 0.0), Point::from_xy(x + len.max(1.0), 0.0),
            vec![GradientStop::new(0.0, col(color, 0.0)), GradientStop::new(0.5, col(color, a)), GradientStop::new(1.0, col(color, 0.0))],
            SpreadMode::Pad, Transform::identity()),
    ) {
        pm.fill_rect(r, &Paint { shader: g, anti_alias: true, ..Default::default() }, tf(), None);
    }
}

/// Front layer at animation state `a`.
fn draw_front(pm: &mut PixmapMut, s: &Scene, a: Anim, wf: f32, hf: f32) {
    let (t, tp, k) = (a.t, a.tp, a.k);
    // Aurora curtains undulate, kept to the sky above the mountains.
    if !s.ribbons.is_empty() {
        let mut layer = Pixmap::new(pm.width(), pm.height()).unwrap();
        for (i, r) in s.ribbons.iter().enumerate() {
            let d = i as f64;
            let mut r2 = r.clone();
            r2.y += 0.01 * k * (t * 0.3 + d).sin();
            r2.phase += tp * (0.45 + d * 0.2);
            r2.alpha *= 1.0 + 0.15 * k * (t * 0.8 + r.phase).sin();
            draw_ribbon(&mut layer.as_mut(), &r2, wf, hf);
        }
        let mut mask = None;
        if !s.ridges.is_empty() {
            let mut pb = PathBuilder::new();
            pb.move_to(0.0, 0.0);
            for i in 0..=120 {
                let x = i as f64 / 120.0;
                let y = s.ridges.iter().map(|r| ridge_y(r, x)).fold(f64::MAX, f64::min);
                pb.line_to(x as f32 * wf, y as f32 * hf);
            }
            pb.line_to(wf, 0.0);
            pb.close();
            if let Some(p) = pb.finish() {
                let mut m = Mask::new(pm.width(), pm.height()).unwrap();
                m.fill_path(&p, FillRule::Winding, true, tf());
                mask = Some(m);
            }
        }
        pm.draw_pixmap(0, 0, layer.as_ref(), &PixmapPaint::default(), Transform::identity(), mask.as_ref());
    }
    if k > 0.001 {
        // Nebulae drift and breathe.
        for (i, nb) in s.nebulae.iter().enumerate() {
            let d = i as f64;
            let (x, y) = ((nb.x + 0.025 * k * (t * 0.25 + d * 2.1).sin()) as f32 * wf, (nb.y + 0.015 * k * (t * 0.21 + d * 1.3).cos()) as f32 * hf);
            let r = (nb.r * (1.0 + 0.07 * (t * 0.4 + d).sin())) as f32 * wf;
            radial(pm, x, y, r, vec![GradientStop::new(0.0, col(&nb.color, nb.alpha * 0.3 * k * (0.5 + 0.5 * (t * 0.5 + d * 1.7).sin()))),
                GradientStop::new(1.0, col(&nb.color, 0.0))], None);
        }
        // Twinkling stars and an occasional shooting star.
        if s.stars {
            let band = s.star_band.unwrap_or(0.55) as f32;
            for i in 0..s.star_count.unwrap_or(140).min(80) {
                let d = i as f64;
                let tw = 0.45 + 0.55 * (t * (1.2 + hash(d, 2.7) * 2.6) + d).sin();
                if tw <= 0.6 { continue; }
                let (x, y) = (hash(d, 1.0) as f32 * wf, hash(d, 2.0) as f32 * hf * band);
                let r = ((1.0 + hash(d, 3.0) * 1.2) as f32 * (wf / 1600.0)).max(0.6);
                radial(pm, x, y, r * 4.0, vec![GradientStop::new(0.0, col("#FFFFFF", (tw - 0.6) * 1.8 * k)), GradientStop::new(1.0, col("#FFFFFF", 0.0))], None);
            }
            let n = (tp / 7.0).floor();
            let local = tp - n * 7.0;
            if tp > 0.0 && local < 1.1 && s.meteors.is_empty() {
                let p = local / 1.1;
                let (hx, hy) = (0.15 + 0.7 * hash(n, 41.0), 0.08 + 0.3 * hash(n, 42.0));
                let (x1, y1) = ((hx + 0.18 * p) as f32 * wf, (hy + 0.10 * p) as f32 * hf);
                let (x0, y0) = (x1 - 0.09 * wf, y1 - 0.05 * hf);
                if let Some(g) = LinearGradient::new(Point::from_xy(x0, y0), Point::from_xy(x1, y1),
                    vec![GradientStop::new(0.0, col("#FFFFFF", 0.0)), GradientStop::new(1.0, col("#FFFFFF", 0.8 * (p * PI).sin() * k))],
                    SpreadMode::Pad, Transform::identity()) {
                    let mut pb = PathBuilder::new();
                    pb.move_to(x0, y0);
                    pb.line_to(x1, y1);
                    if let Some(path) = pb.finish() {
                        let st = Stroke { width: (wf / 700.0).max(1.0), line_cap: LineCap::Round, ..Default::default() };
                        pm.stroke_path(&path, &Paint { shader: g, anti_alias: true, ..Default::default() }, &st, tf(), None);
                    }
                }
            }
        }
        // Breathing sun / moon glow.
        if let Some(sun) = &s.sun {
            let (cx, cy, r) = (sun.x as f32 * wf, sun.y as f32 * hf, sun.r as f32 * wf);
            let b = (t * 1.1).sin();
            radial(pm, cx, cy, r * 4.0 * (1.0 + 0.08 * k * b) as f32,
                vec![GradientStop::new(0.0, col(&sun.color, sun.glow * 0.25 * k * (0.5 + 0.5 * b))), GradientStop::new(1.0, col(&sun.color, 0.0))], None);
        }
    }
    // Retro sun: stripes scroll down.
    if let Some(sun) = s.sun.as_ref().filter(|s| s.stripes.unwrap_or(0) > 0) {
        if tp > 0.0 {
            draw_sun_disc(pm, sun, frac(tp * 0.45), wf, hf, s.grid.as_ref().map(|g| g.horizon as f32 * hf));
        }
    }
    // Planets; moons drift on their orbits and rings tilt a little.
    for (i, p) in s.planets.iter().enumerate() {
        let d = i as f64;
        let mut q = p.clone();
        if i > 0 {
            q.x += 0.012 * k * (t * 0.3 + d).sin();
            q.y += 0.008 * k * (t * 0.3 + d).cos();
        }
        draw_planet(pm, &q, 0.03 * k * (t * 0.5 + d).sin(), wf, hf);
    }
    // Shooting stars stream along their paths.
    for (i, m) in s.meteors.iter().enumerate() {
        let (ang, d) = (m.angle.to_radians(), i as f64);
        let p = frac(hash(d, 61.0) + tp * 0.22 * (0.7 + 0.6 * hash(d, 62.0)));
        let fade = (p * PI).sin();
        let travel = (p - 0.5) * 0.5;
        let m2 = Meteor { x: m.x + ang.cos() * travel, y: m.y + ang.sin() * travel * (wf / hf) as f64, len: m.len * (0.4 + 0.6 * fade),
            angle: m.angle, width: m.width, color: m.color.clone() };
        draw_meteor(pm, &m2, wf, hf, fade);
    }
    // Light rays sway and pulse.
    for (i, ray) in s.rays.iter().enumerate() {
        let d = i as f64;
        let sx = ray.x + 0.028 * k * (t * 0.55 + d * 1.9).sin();
        let (x0, x1, rw) = ((sx - ray.w / 2.0) as f32 * wf, (sx + ray.w / 2.0) as f32 * wf, ray.w as f32 * wf);
        if let Some(p) = poly(&[(x0, 0.0), (x1, 0.0), (x1 + rw, hf), (x0 - rw * 0.4, hf)]) {
            let al = ray.alpha * (1.0 + 0.3 * k * (t * 0.7 + d).sin());
            let paint = Paint { shader: vgrad(0.0, hf, vec![GradientStop::new(0.0, col("#FFFFFF", al)), GradientStop::new(1.0, col("#FFFFFF", 0.0))]), anti_alias: true, ..Default::default() };
            pm.fill_path(&p, &paint, FillRule::Winding, tf(), None);
        }
    }
    // Retro floor lines scroll towards you.
    if let Some(g) = &s.grid {
        let hy = g.horizon as f32 * hf;
        let scroll = frac(tp * 0.65) as f32;
        let mut pb = PathBuilder::new();
        for j in 0..14 {
            let y = hy + ((j as f32 + scroll) / 14.0).powf(2.2) * (hf - hy);
            pb.move_to(0.0, y);
            pb.line_to(wf, y);
        }
        stroke(pm, pb.finish(), col(&g.color, g.alpha), (wf / 900.0).max(1.0));
    }
    draw_layer(pm, s, true, a, wf, hf);
    // Mist, ridges (pines sway), water. Layering rule (same in the Swift app): mist with y < first ridge base
    // goes behind all ridges; after ridge i, mist with base_i <= y < base_{i+1}; water just before the first
    // ridge whose base is below the waterline.
    let water_y = s.water.as_ref().map(|w| w.y).unwrap_or(2.0);
    let mut water_drawn = false;
    let first_base = s.ridges.first().map(|r| r.base).unwrap_or(1.0);
    for (mi, m) in s.mist.iter().enumerate().filter(|(_, m)| m.y < first_base) { draw_mist(pm, m, mi, a, wf, hf); }
    for (ri, ridge) in s.ridges.iter().enumerate() {
        if !water_drawn && ridge.base > water_y {
            draw_water(pm, s, a, wf, hf);
            water_drawn = true;
        }
        draw_ridge(pm, ridge, a, wf, hf);
        let next = s.ridges.get(ri + 1).map(|r| r.base).unwrap_or(9.0);
        for (mi, m) in s.mist.iter().enumerate().filter(|(_, m)| m.y >= ridge.base && m.y < next) { draw_mist(pm, m, mi, a, wf, hf); }
    }
    if !water_drawn && s.water.is_some() { draw_water(pm, s, a, wf, hf); }
    for b in &s.blocks {
        let (x, y, bw, bh) = (b.x as f32 * wf, b.y as f32 * hf, b.w as f32 * wf, b.h as f32 * hf);
        rect_fill(pm, x, y, bw, bh, Shader::SolidColor(col(&b.color, 1.0)));
        rect_fill(pm, x, y + bh * 0.82, bw, bh * 0.18, Shader::SolidColor(col("#000000", 0.18)));
    }
    draw_layer(pm, s, false, a, wf, hf);
    // Pulsing glows (campfire, lighthouse lamp, eclipse corona, beacons…).
    if k > 0.001 {
        for (i, c) in s.circles.iter().enumerate() {
            if c.moves() { continue; }
            let Some(g) = c.glow.filter(|g| *g > 0.0) else { continue };
            let al = c.alpha.unwrap_or(1.0) * 0.3 * k * (0.5 + 0.5 * (t * 2.2 + i as f64 * 1.3).sin());
            radial(pm, c.x as f32 * wf, c.y as f32 * hf, c.r as f32 * wf * g as f32,
                vec![GradientStop::new(0.0, col(&c.color, al)), GradientStop::new(1.0, col(&c.color, 0.0))], None);
        }
    }
    // Spinning, bobbing coins.
    for (i, c) in s.coins.iter().enumerate() {
        let d = i as f64;
        let r = c.r as f32 * wf;
        let (x, y) = (c.x as f32 * wf, (c.y + 0.012 * k * (t * 3.2 + d * 1.5).sin()) as f32 * hf);
        let sq = ((1.0 - k * (1.0 - (t * 2.5 + d).cos().abs())) as f32).max(0.05);
        fill(pm, oval(x - r * 0.7 * sq, y - r, r * 1.4 * sq, 2.0 * r), col(&c.color, 1.0));
        fill(pm, oval(x - r * 0.25 * sq, y - r * 0.6, r * 0.3 * sq, r), col("#FFFFFF", 0.45));
    }
    // Fish swim (tails wag); bubbles rise.
    for (i, f) in s.fish.iter().enumerate() {
        let x = frac((f.x + 0.1) / 1.2 + tp * 0.012 * if f.dir >= 0.0 { 1.0 } else { -1.0 }) * 1.2 - 0.1;
        let y = f.y + 0.008 * k * (t * 0.9 + f.x * 10.0).sin();
        draw_fish(pm, &Fish { x, y, s: f.s, color: f.color.clone(), dir: f.dir }, k * (t * 7.0 + i as f64).sin(), wf, hf);
    }
    if let Some(n) = s.bubbles {
        for i in 0..n {
            let d = i as f64;
            let r = (0.003 + 0.007 * hash(d, 21.0)) as f32 * wf;
            let yy = frac(hash(d, 23.0) - tp * 0.03 * (0.6 + 0.8 * hash(d, 24.0)));
            let xx = hash(d, 22.0) + 0.006 * k * (t * 1.5 + d).sin();
            let (x, y) = (xx as f32 * wf, yy as f32 * hf);
            fill(pm, PathBuilder::from_circle(x, y, r), col("#FFFFFF", 0.16));
            stroke(pm, PathBuilder::from_circle(x, y, r), col("#FFFFFF", 0.45), (r * 0.18).max(1.0));
            fill(pm, oval(x - r * 0.5, y - r * 0.55, r * 0.4, r * 0.4), col("#FFFFFF", 0.7));
        }
    }
    // Hovering UFO (pulsing beam, blinking rim lights) and hopping aliens.
    for (i, u) in s.ufos.iter().enumerate() {
        let d = i as f64;
        let u2 = Ufo { x: u.x + 0.01 * k * (t * 0.5 + d).sin(), y: u.y + 0.012 * k * (t * 1.4 + d).sin(), w: u.w, color: u.color.clone(), beam: u.beam };
        let blink = if k > 0.01 { ((t * 4.0).floor() as i64).rem_euclid(5) } else { -1 };
        draw_ufo(pm, &u2, wf, hf, 1.0 - 0.25 * k + 0.25 * k * (t * 2.4).sin(), blink, k);
    }
    for (i, al) in s.aliens.iter().enumerate() {
        let a2 = Alien { x: al.x, y: al.y - (t * 2.4 + i as f64 * 2.1).sin().abs() * 0.012 * k, s: al.s, color: al.color.clone() };
        draw_alien(pm, &a2, wf, hf);
    }
    // Oscilloscope scan beam.
    if let Some(sc) = s.scan.as_ref().filter(|_| k > 0.001) {
        let x = frac(tp * 0.12) as f32 * wf;
        if let Some(g) = LinearGradient::new(Point::from_xy(x - 0.08 * wf, 0.0), Point::from_xy(x, 0.0),
            vec![GradientStop::new(0.0, col(sc, 0.0)), GradientStop::new(1.0, col(sc, 0.22 * k))], SpreadMode::Pad, Transform::identity()) {
            rect_fill(pm, x - 0.08 * wf, 0.0, 0.08 * wf, hf, g);
        }
        rect_fill(pm, x, 0.0, (wf / 800.0).max(1.0), hf, Shader::SolidColor(col(sc, 0.55 * k)));
    }
    for (i, w) in s.waves.iter().enumerate() {
        let mut w2 = w.clone();
        w2.phase -= tp * (2.4 + i as f64 * 1.1);
        draw_wave(pm, &w2, wf, hf);
    }
    for d in &s.dots { draw_dots(pm, d, a, wf, hf); }
    for st in &s.streaks { draw_streaks(pm, st, a, wf, hf); }
    draw_motes(pm, a, wf, hf);
}

/// Soft light motes rising while focusing (fade in/out with `a.k`).
fn draw_motes(pm: &mut PixmapMut, a: Anim, wf: f32, hf: f32) {
    if a.k <= 0.01 { return; }
    for i in 0..34 {
        let d = i as f64;
        let y = frac(hash(d, 51.0) - a.tp * 0.012 * (0.5 + hash(d, 52.0))) * 0.85;
        let x = hash(d, 53.0) + 0.02 * (a.t * 0.7 + d * 1.9).sin();
        let r = (0.0008 + 0.0016 * hash(d, 54.0)) as f32 * wf;
        let al = 0.45 * a.k * (0.45 + 0.55 * (a.t * 1.8 + d).sin());
        if al <= 0.0 { continue; }
        radial(pm, x as f32 * wf, y as f32 * hf, r * 3.2, vec![GradientStop::new(0.0, col("#D7F3FF", al)), GradientStop::new(1.0, col("#74D0F5", 0.0))], None);
    }
}

fn round_stroke(pm: &mut PixmapMut, path: Option<Path>, color: Color, width: f32) {
    if let Some(p) = path {
        let paint = Paint { shader: Shader::SolidColor(color), anti_alias: true, ..Default::default() };
        let st = Stroke { width, line_cap: LineCap::Round, line_join: LineJoin::Round, ..Default::default() };
        pm.stroke_path(&p, &paint, &st, tf(), None);
    }
}

/// City, shapes, lines and circles behind the ridges (`back`) or in front, with their motions:
/// train (slide), lighthouse beam (sweep), flames (flicker), jellyfish (bob), bamboo and coral (sway),
/// light pulses running along circuit traces (flow), flickering city windows.
fn draw_layer(pm: &mut PixmapMut, s: &Scene, back: bool, a: Anim, wf: f32, hf: f32) {
    let (t, tp, k) = (a.t, a.tp, a.k);
    let slide_dx = |v: f64| frac(0.5 + tp * v) * 1.6 - 0.8;
    for c in s.city.iter().filter(|c| c.back.unwrap_or(false) == back) { draw_city(pm, c, a, wf, hf); }
    for (i, sh) in s.shapes.iter().enumerate() {
        if sh.back.unwrap_or(false) != back || sh.points.len() < 3 { continue; }
        let d = i as f64;
        let mut pts: Vec<(f64, f64)> = sh.points.iter().map(|p| (p[0], p[1])).collect();
        if let Some(v) = sh.slide { let dx = slide_dx(v); for p in &mut pts { p.0 += dx; } }
        if let Some(b) = sh.bob {
            let ph = sh.bob_phase.unwrap_or(sh.points[0][0] * 10.0);
            let dy = b * k * (t * 0.8 + ph).sin();
            // the bell pulses: a little narrower and wider around its centre
            let cx = pts.iter().map(|p| p.0).sum::<f64>() / pts.len() as f64;
            let sx = 1.0 + 0.06 * k * (t * 2.0 + ph).sin();
            for p in &mut pts { *p = (cx + (p.0 - cx) * sx, p.1 + dy); }
        }
        if let Some(sw) = sh.sweep {
            let (o, ang) = (pts[0], sw * k * (t * 0.55).sin());
            for p in &mut pts {
                let (dx, dy) = ((p.0 - o.0) * wf as f64, (p.1 - o.1) * hf as f64);
                *p = (o.0 + (dx * ang.cos() - dy * ang.sin()) / wf as f64, o.1 + (dx * ang.sin() + dy * ang.cos()) / hf as f64);
            }
        }
        if sh.flicker.unwrap_or(false) {
            let base = pts.iter().map(|p| p.1).fold(f64::MIN, f64::max);
            let st = 1.0 + k * (0.12 * (t * 6.5 + d).sin() + 0.06 * (t * 5.2 + d * 2.0).cos());
            let sway = 0.03 * k * (t * 6.5 + d * 1.7).sin();
            for p in &mut pts { *p = (p.0 + sway * (base - p.1), base - (base - p.1) * st); }
        }
        let fp: Vec<(f32, f32)> = pts.iter().map(|p| (p.0 as f32 * wf, p.1 as f32 * hf)).collect();
        fill(pm, poly(&fp), col(&sh.color, sh.alpha.unwrap_or(1.0)));
    }
    for (i, l) in s.lines.iter().enumerate() {
        if l.back.unwrap_or(false) != back || l.points.len() < 2 { continue; }
        let d = i as f64;
        let mut pts: Vec<(f64, f64)> = l.points.iter().map(|p| (p[0], p[1])).collect();
        if let Some(sw) = l.sway {
            let off = sw * k * (t * (0.8 + (i % 3) as f64 * 0.25) + d * 1.4).sin();
            let bottom = pts.iter().map(|p| p.1).fold(f64::MIN, f64::max);
            let top = pts.iter().map(|p| p.1).fold(f64::MAX, f64::min);
            let span = (bottom - top).max(0.001);
            for p in &mut pts { p.0 += off * (bottom - p.1) / span; }
        }
        if let Some(b) = l.bob {
            let dy = b * k * (t * 0.8 + l.bob_phase.unwrap_or(l.points[0][0] * 10.0)).sin();
            for (j, p) in pts.iter_mut().enumerate() {
                p.1 += dy;
                if j > 0 { p.0 += 0.004 * k * (t * 2.2 + j as f64 * 1.3 + d).sin(); }
            }
        }
        let mut pb = PathBuilder::new();
        pb.move_to(pts[0].0 as f32 * wf, pts[0].1 as f32 * hf);
        for p in &pts[1..] { pb.line_to(p.0 as f32 * wf, p.1 as f32 * hf); }
        round_stroke(pm, pb.finish(), col(&l.color, l.alpha.unwrap_or(1.0)), (l.width as f32 * wf).max(1.0));
        if l.flow.unwrap_or(false) && k > 0.01 {
            // a glowing pulse travels the trace (by length)
            let segs: Vec<f64> = l.points.windows(2).map(|w| (((w[1][0] - w[0][0]) * wf as f64).powi(2) + ((w[1][1] - w[0][1]) * hf as f64).powi(2)).sqrt()).collect();
            let total: f64 = segs.iter().sum();
            if total <= 0.0 { continue; }
            let mut dist = frac(tp * 0.25 + hash(d, 71.0)) * total;
            for (j, len) in segs.iter().enumerate() {
                if dist <= *len {
                    let (p0, p1, f) = (l.points[j], l.points[j + 1], if *len > 0.0 { dist / len } else { 0.0 });
                    radial(pm, ((p0[0] + (p1[0] - p0[0]) * f) as f32) * wf, ((p0[1] + (p1[1] - p0[1]) * f) as f32) * hf, 0.012 * wf,
                        vec![GradientStop::new(0.0, col("#F4FFB8", 0.9 * k)), GradientStop::new(0.4, col("#C8F06A", 0.45 * k)), GradientStop::new(1.0, col("#FFB040", 0.0))], None);
                    break;
                }
                dist -= len;
            }
        }
    }
    for c in s.circles.iter().filter(|c| c.back.unwrap_or(false) == back) {
        let (mut x, mut y) = (c.x, c.y);
        if let Some(v) = c.slide { x += slide_dx(v); }
        if let Some(b) = c.bob { y += b * k * (t * 0.8 + c.bob_phase.unwrap_or(c.x * 10.0)).sin(); }
        let (px, py, r, al) = (x as f32 * wf, y as f32 * hf, c.r as f32 * wf, c.alpha.unwrap_or(1.0));
        if let Some(g) = c.glow.filter(|g| *g > 0.0) {
            radial(pm, px, py, r * g as f32, vec![GradientStop::new(0.0, col(&c.color, al * 0.5)), GradientStop::new(1.0, col(&c.color, 0.0))], None);
        }
        if c.fill.unwrap_or(true) { fill(pm, PathBuilder::from_circle(px, py, r.max(0.1)), col(&c.color, al)); }
        if let Some(st) = c.stroke.filter(|w| *w > 0.0) { stroke(pm, PathBuilder::from_circle(px, py, r.max(0.1)), col(&c.color, al), (st as f32 * wf).max(1.0)); }
    }
}

/// Buildings left to right with random widths/heights; a share (`lit`) of their windows glow, and a few flicker.
fn draw_city(pm: &mut PixmapMut, c: &City, a: Anim, wf: f32, hf: f32) {
    let (mut x, mut n) = (0.0f64, 0u32);
    while x < 1.0 && n < 300 {
        let d = n as f64;
        let w = c.wmin + (c.wmax - c.wmin) * hash(d, c.seed + 1.0);
        let h = c.hmin + (c.hmax - c.hmin) * hash(d, c.seed + 2.0);
        let top = c.base - h;
        rect_fill(pm, x as f32 * wf, top as f32 * hf, w as f32 * wf + 1.0, hf - top as f32 * hf, Shader::SolidColor(col(&c.color, 1.0)));
        let (mut j, mut row) = (0u32, top + 0.02);
        while row < c.base.min(1.0) - 0.015 {
            let mut colx = x + 0.006;
            while colx < x + w - 0.008 {
                let id = d * 97.0 + j as f64;
                if hash(id, c.seed + 5.0) < c.lit {
                    let mut al = 1.0;
                    if a.k > 0.001 && hash(id, c.seed + 8.0) < 0.12 {
                        al = 1.0 - a.k * 0.75 * (a.t * (0.4 + hash(id, c.seed + 9.0) * 1.2) + hash(id, c.seed + 10.0) * 20.0).sin().max(0.0);
                    }
                    rect_fill(pm, colx as f32 * wf, row as f32 * hf, 0.005 * wf, 0.009 * hf, Shader::SolidColor(col(&c.light, al)));
                }
                j += 1;
                colx += 0.012;
            }
            row += 0.022;
        }
        x += w;
        n += 1;
    }
}

fn draw_dots(pm: &mut PixmapMut, d: &Dots, a: Anim, wf: f32, hf: f32) {
    let (t, tp, k) = (a.t, a.tp, a.k);
    let motion = d.motion.clone().unwrap_or_else(|| if d.glow.unwrap_or(0.0) > 0.0 { "float".into() } else { "still".into() });
    let (sx, sy) = ((d.x1 - d.x0).max(0.05), (d.y1 - d.y0).max(0.05));
    for i in 0..d.count {
        let n = i as f64;
        let (mut fx, mut fy, mut pulse, mut spin) = (hash(n, d.seed + 1.0), hash(n, d.seed + 2.0), 1.0, 0.0);
        match motion.as_str() {
            "fall" => {
                fy = frac(fy + tp * 0.035 * (0.6 + 0.8 * hash(n, d.seed + 6.0)));
                fx += 0.012 * k * (t * 0.8 + n).sin() / sx;
                spin = n + tp * (1.0 + 2.0 * hash(n, d.seed + 7.0));
            }
            "rise" => {
                fy = frac(fy - tp * 0.05 * (0.6 + 0.8 * hash(n, d.seed + 6.0)));
                fx += 0.02 * k * (t * 1.3 + n).sin() / sx;
                pulse = 0.35 + 0.65 * fy;
            }
            "wander" => {
                fx += 0.03 * k * (t * (0.3 + 0.3 * hash(n, d.seed + 7.0)) + n * 1.7).sin() / sx;
                fy += 0.025 * k * (t * (0.25 + 0.3 * hash(n, d.seed + 8.0)) + n).cos() / sy;
                let s = (t * (0.9 + hash(n, d.seed + 9.0)) + n * 2.1).sin();
                pulse = 1.0 - k + k * (0.1 + 0.9 * s * s);
            }
            "float" => {
                fx += 0.012 * k * (t * 0.3 + n * 1.7).sin() / sx;
                fy += 0.010 * k * (t * 0.25 + n).cos() / sy;
                pulse = 1.0 - k * 0.45 * (0.5 - 0.5 * (t * 1.5 + n * 2.1).sin());
            }
            _ => {}
        }
        let x = (d.x0 + (d.x1 - d.x0) * fx) as f32 * wf;
        let y = (d.y0 + (d.y1 - d.y0) * fy) as f32 * hf;
        let r = (d.rmin + (d.rmax - d.rmin) * hash(n, d.seed + 3.0)) as f32 * wf;
        let al = d.alpha * (0.5 + 0.5 * hash(n, d.seed + 4.0)) * pulse;
        if let Some(g) = d.glow.filter(|g| *g > 0.0) {
            radial(pm, x, y, r * g as f32, vec![GradientStop::new(0.0, col(&d.color, al * 0.55)), GradientStop::new(1.0, col(&d.color, 0.0))], None);
        }
        match d.shape.as_deref() {
            Some("petal") => {
                // tumbling petal: turns and flips as it falls
                let flip = (0.35 + 0.65 * (spin * 0.7).cos().abs()) as f32;
                if let Some(p) = oval(-r, -r * 0.6 * flip, 2.0 * r, 1.2 * r * flip) {
                    let paint = Paint { shader: Shader::SolidColor(col(&d.color, al)), anti_alias: true, ..Default::default() };
                    let ts = tf().pre_translate(x, y).pre_concat(Transform::from_rotate(spin.to_degrees() as f32));
                    pm.fill_path(&p, &paint, FillRule::Winding, ts, None);
                }
            }
            Some("square") => fill(pm, Rect::from_xywh(x - r, y - r, 2.0 * r, 2.0 * r).map(PathBuilder::from_rect), col(&d.color, al)),
            _ => fill(pm, PathBuilder::from_circle(x, y, r.max(0.1)), col(&d.color, al)),
        }
    }
}

fn draw_streaks(pm: &mut PixmapMut, s: &Streaks, a: Anim, wf: f32, hf: f32) {
    let ang = s.angle.to_radians();
    for i in 0..s.count {
        let n = i as f64;
        // Falls along its own direction; wraps to the top of its band.
        let fy0 = hash(n, s.seed + 2.0);
        let fy = frac(fy0 + a.tp * 0.9 * (0.7 + 0.3 * hash(n, s.seed + 5.0)));
        let dy = (fy - fy0) * (s.y1 - s.y0) * hf as f64;
        let y = (s.y0 + (s.y1 - s.y0) * fy) * hf as f64;
        let x = (s.x0 + (s.x1 - s.x0) * hash(n, s.seed + 1.0)) * wf as f64 + dy * ang.cos() / ang.sin().max(0.2);
        let l = s.len * wf as f64 * (0.6 + 0.4 * hash(n, s.seed + 3.0));
        let mut pb = PathBuilder::new();
        pb.move_to(x as f32, y as f32);
        pb.line_to((x + ang.cos() * l) as f32, (y + ang.sin() * l) as f32);
        round_stroke(pm, pb.finish(), col(&s.color, s.alpha * (0.5 + 0.5 * hash(n, s.seed + 4.0))), (s.width as f32 * wf).max(1.0));
    }
}

/// Bands (colors top to bottom, repeated twice), optional craters, a soft shadow on the lower right,
/// optional ring (tilted by `tilt` radians).
fn draw_planet(pm: &mut PixmapMut, p: &Planet, tilt: f64, wf: f32, hf: f32) {
    let (cx, cy, r) = (p.x as f32 * wf, p.y as f32 * hf, p.r as f32 * wf);
    let ring_ts = tf().pre_translate(cx, cy).pre_concat(Transform::from_rotate(tilt.to_degrees() as f32));
    let ring_oval = oval(-r * 2.1, -r * 0.42, r * 4.2, r * 0.84);
    let ring_paint = |c: &str| Paint { shader: Shader::SolidColor(col(c, 0.85)), anti_alias: true, ..Default::default() };
    if let (Some(ring), Some(o)) = (&p.ring, &ring_oval) {
        pm.stroke_path(o, &ring_paint(ring), &Stroke { width: r * 0.16, ..Default::default() }, ring_ts, None);
    }
    let Some(disc) = PathBuilder::from_circle(cx, cy, r) else { return };
    let mut mask = Mask::new(pm.width(), pm.height()).unwrap();
    mask.fill_path(&disc, FillRule::Winding, true, tf());
    let bands = p.colors.len() * 2;
    for k in 0..bands {
        if let Some(rc) = Rect::from_xywh(cx - r, cy - r + k as f32 * 2.0 * r / bands as f32, 2.0 * r, 2.0 * r / bands as f32 + 1.0) {
            let paint = Paint { shader: Shader::SolidColor(col(&p.colors[k % p.colors.len()], 1.0)), anti_alias: true, ..Default::default() };
            pm.fill_rect(rc, &paint, tf(), Some(&mask));
        }
    }
    for cr in p.craters.iter().flatten() {
        let (ccx, ccy, rr) = (cx + cr.dx as f32 * r, cy + cr.dy as f32 * r, cr.r as f32 * r);
        if let Some(c) = PathBuilder::from_circle(ccx, ccy, rr) {
            let paint = Paint { shader: Shader::SolidColor(col("#000000", 0.16)), anti_alias: true, ..Default::default() };
            pm.fill_path(&c, &paint, FillRule::Winding, tf(), Some(&mask));
        }
        if let Some(c) = oval(ccx - rr * 0.8, ccy - rr * 0.95, rr * 1.4, rr * 1.2) {
            let paint = Paint { shader: Shader::SolidColor(col("#FFFFFF", 0.10)), anti_alias: true, ..Default::default() };
            pm.fill_path(&c, &paint, FillRule::Winding, tf(), Some(&mask));
        }
    }
    let shade = p.shade.unwrap_or(0.55);
    if let Some(g) = RadialGradient::new(Point::from_xy(cx - r * 0.45, cy - r * 0.45), Point::from_xy(cx - r * 0.45, cy - r * 0.45), r * 2.0,
        vec![GradientStop::new(0.0, col("#000000", 0.0)), GradientStop::new(0.45, col("#000000", 0.0)), GradientStop::new(1.0, col("#000000", shade))],
        SpreadMode::Pad, Transform::identity()) {
        pm.fill_path(&disc, &Paint { shader: g, anti_alias: true, ..Default::default() }, FillRule::Winding, tf(), None);
    }
    if let (Some(ring), Some(o)) = (&p.ring, &ring_oval) { // front half of the ring over the planet
        let mut front = Mask::new(pm.width(), pm.height()).unwrap();
        if let Some(rc) = Rect::from_xywh(cx - r * 3.2, cy, r * 6.4, r * 2.0) {
            front.fill_path(&PathBuilder::from_rect(rc), FillRule::Winding, false, tf());
        }
        pm.stroke_path(o, &ring_paint(ring), &Stroke { width: r * 0.16, ..Default::default() }, ring_ts, Some(&front));
    }
}

fn draw_fish(pm: &mut PixmapMut, f: &Fish, wag: f64, wf: f32, hf: f32) {
    let (x, y, s) = (f.x as f32 * wf, f.y as f32 * hf, f.s as f32 * wf);
    let d = if f.dir >= 0.0 { 1.0 } else { -1.0 };
    let wy = s * 0.3 * wag as f32;
    fill(pm, oval(x - s, y - s * 0.45, 2.0 * s, s * 0.9), col(&f.color, 1.0));
    fill(pm, poly(&[(x - d * s * 0.8, y), (x - d * s * 1.6, y - s * 0.5 + wy), (x - d * s * 1.6, y + s * 0.5 + wy)]), col(&f.color, 1.0));
    fill(pm, oval(x + d * s * 0.5 - s * 0.14, y - s * 0.22, s * 0.28, s * 0.28), col("#FFFFFF", 0.9));
    fill(pm, oval(x + d * s * 0.5 - s * 0.07, y - s * 0.15, s * 0.14, s * 0.14), col("#10202A", 1.0));
}

fn draw_ufo(pm: &mut PixmapMut, u: &Ufo, wf: f32, hf: f32, beam_alpha: f64, blink: i64, k: f64) {
    let (x, y, w) = (u.x as f32 * wf, u.y as f32 * hf, u.w as f32 * wf);
    if u.beam {
        if let Some(p) = poly(&[(x - w * 0.22, y), (x + w * 0.22, y), (x + w * 0.75, hf), (x - w * 0.75, hf)]) {
            let paint = Paint { shader: vgrad(y, hf, vec![GradientStop::new(0.0, col("#D8FFB0", 0.45 * beam_alpha)), GradientStop::new(1.0, col("#D8FFB0", 0.04))]), anti_alias: true, ..Default::default() };
            pm.fill_path(&p, &paint, FillRule::Winding, tf(), None);
        }
    }
    fill(pm, oval(x - w * 0.22, y - w * 0.26, w * 0.44, w * 0.4), col("#BDF0FF", 0.75));
    fill(pm, oval(x - w / 2.0, y - w * 0.1, w, w * 0.24), col(&u.color, 1.0));
    for j in 0..5i64 {
        let lx = x - w * 0.32 + j as f32 * w * 0.16;
        // rim lights chase round while animating
        let al = if blink < 0 || j == blink { 1.0 } else { 1.0 - 0.6 * k };
        fill(pm, oval(lx - w * 0.025, y - w * 0.005, w * 0.05, w * 0.05), col(if j % 2 == 0 { "#FFE36E" } else { "#8CFF9E" }, al));
    }
}

fn draw_water(pm: &mut PixmapMut, scene: &Scene, a: Anim, wf: f32, hf: f32) {
    let Some(w) = &scene.water else { return };
    let y = w.y as f32 * hf;
    rect_fill(pm, 0.0, y, wf, hf - y, vgrad(y, hf, vec![GradientStop::new(0.0, col(&w.top, 1.0)), GradientStop::new(1.0, col(&w.bottom, 1.0))]));
    for i in 0..18 {
        let yy = y + (hf - y) * hash(i as f64, 9.0) as f32;
        let xx = wf * hash(i as f64, 10.0) as f32;
        let len = wf * (0.05 + 0.12 * hash(i as f64, 11.0) as f32);
        rect_fill(pm, xx, yy, len, (hf / 600.0).max(1.0), Shader::SolidColor(col("#FFFFFF", 0.18)));
    }
    // Shimmer ripples drifting across the water (still at rest).
    for i in 0..20 {
        let d = i as f64;
        let dir = if i % 2 == 0 { 1.0 } else { -1.0 };
        let x = frac(hash(d, 7.7) + a.tp * 0.012 * (0.5 + hash(d, 34.0)) * dir) * 1.3 - 0.15;
        let yy = w.y + (1.0 - w.y) * (0.05 + 0.9 * hash(d, 31.0));
        let len = 0.05 + 0.12 * hash(d, 33.0);
        let al = (0.10 + 0.12 * hash(d, 35.0)) * (1.0 + 0.35 * a.k * (a.t * 1.6 + d).sin());
        hline_glow(pm, x as f32 * wf, yy as f32 * hf, len as f32 * wf, (hf / 500.0).max(1.5), "#D2EAF4", al);
    }
}

fn draw_ridge(pm: &mut PixmapMut, r: &Ridge, a: Anim, wf: f32, hf: f32) {
    let mut pb = PathBuilder::new();
    pb.move_to(0.0, hf);
    let steps = 240;
    for i in 0..=steps {
        let x = i as f64 / steps as f64;
        pb.line_to(x as f32 * wf, ridge_y(r, x) as f32 * hf);
    }
    pb.line_to(wf, hf);
    pb.close();
    if r.pine > 0.0 {
        let n = (1.0 / 0.012) as i32 + 1;
        for i in 0..=n {
            let x = i as f64 * 0.012;
            let th = r.pine * (0.6 + 0.4 * hash(i as f64, r.phase));
            let base = ridge_y(r, x) + 0.01;
            let half = th * 0.28 * (hf as f64 / wf as f64);
            // the base stays on the ridge; only the tip sways
            let sway = (a.t * 1.1 + i as f64 * 0.5).sin() * 0.0018 * a.k;
            pb.move_to(((x - half) * wf as f64) as f32, (base * hf as f64) as f32);
            pb.line_to(((x + sway) * wf as f64) as f32, ((base - th) * hf as f64) as f32);
            pb.line_to(((x + half) * wf as f64) as f32, (base * hf as f64) as f32);
            pb.close();
        }
    }
    if let Some(p) = pb.finish() {
        let paint = Paint { shader: Shader::SolidColor(col(&r.color, 1.0)), anti_alias: true, ..Default::default() };
        pm.fill_path(&p, &paint, FillRule::Winding, tf(), None);
    }
}

/// A soft band of mist. While animating it thickens and thins along its length and that pattern drifts
/// to and fro, with three soft puffs travelling through it.
fn draw_mist(pm: &mut PixmapMut, m: &Mist, idx: usize, a: Anim, wf: f32, hf: f32) {
    let y0 = (m.y - m.h / 2.0) as f32 * hf;
    let y1 = (m.y + m.h / 2.0) as f32 * hf;
    let di = idx as f64;
    let band = |pm: &mut PixmapMut, al: f64, x0: f32, x1: f32| {
        rect_fill(pm, x0, y0, x1 - x0, y1 - y0, vgrad(y0, y1, vec![GradientStop::new(0.0, col(&m.color, 0.0)),
            GradientStop::new(0.5, col(&m.color, al)), GradientStop::new(1.0, col(&m.color, 0.0))]));
    };
    if a.k < 0.001 {
        band(pm, m.alpha, 0.0, wf);
        return;
    }
    let drift = (a.t * (0.28 + di * 0.1) + di * 2.1).sin() * 0.08 * a.k;
    let slices = 96;
    for j in 0..slices {
        let xc = (j as f64 + 0.5) / slices as f64;
        let f = 1.0 + 0.3 * a.k * (2.0 * PI * 1.3 * (xc - drift) + di * 2.1).sin();
        // whole-pixel edges so neighbouring slices neither overlap nor leave a gap
        let x0 = (j as f32 * wf / slices as f32).round();
        let x1 = ((j + 1) as f32 * wf / slices as f32).round();
        band(pm, m.alpha * f, x0, x1);
    }
    if a.k <= 0.02 { return; }
    for p in 0..3usize {
        let dir = if (p + idx) % 2 == 0 { 1.0 } else { -1.0 };
        let x = frac(0.2 + 0.33 * p as f64 + di * 0.17 + a.tp * 0.006 * dir) * 1.4 - 0.2;
        let (cx, cy, r) = (x as f32 * wf, m.y as f32 * hf, 0.25 * wf);
        let sy = (m.h / 0.5) as f32 * hf / wf;
        if let Some(g) = RadialGradient::new(Point::from_xy(0.0, 0.0), Point::from_xy(0.0, 0.0), r,
            vec![GradientStop::new(0.0, col(&m.color, m.alpha * 0.35 * a.k)), GradientStop::new(1.0, col(&m.color, 0.0))], SpreadMode::Pad, Transform::identity()) {
            if let Some(rc) = Rect::from_xywh(-r, -r, 2.0 * r, 2.0 * r) {
                pm.fill_rect(rc, &Paint { shader: g, anti_alias: true, ..Default::default() }, tf().pre_translate(cx, cy).pre_scale(1.0, sy), None);
            }
        }
    }
}

fn ribbon_wave(r: &Ribbon, x: f64) -> f64 {
    ((2.0 * PI * r.freq * x + r.phase).sin() + 0.4 * (2.0 * PI * r.freq * 2.3 * x + 1.7 * r.phase).sin()) / 1.4 * r.amp
}

/// Aurora curtain: a wavy band, brightest along its lower edge, fading upwards.
fn draw_ribbon(pm: &mut PixmapMut, r: &Ribbon, wf: f32, hf: f32) {
    let mut pb = PathBuilder::new();
    for i in 0..=200 {
        let x = i as f64 / 200.0;
        let (px, py) = (x as f32 * wf, (r.y + ribbon_wave(r, x)) as f32 * hf);
        if i == 0 { pb.move_to(px, py) } else { pb.line_to(px, py) }
    }
    for i in (0..=200).rev() {
        let x = i as f64 / 200.0;
        pb.line_to(x as f32 * wf, (r.y - r.h + ribbon_wave(r, x) * 1.3) as f32 * hf);
    }
    pb.close();
    let c0 = r.colors.first().cloned().unwrap_or("#FFFFFF".into());
    let c1 = r.colors.last().cloned().unwrap_or(c0.clone());
    if let Some(p) = pb.finish() {
        let paint = Paint {
            shader: vgrad((r.y - r.h - r.amp) as f32 * hf, (r.y + r.amp) as f32 * hf, vec![
                GradientStop::new(0.0, col(&c1, 0.0)), GradientStop::new(0.55, col(&c1, r.alpha * 0.6)), GradientStop::new(1.0, col(&c0, r.alpha))]),
            anti_alias: true, ..Default::default()
        };
        pm.fill_path(&p, &paint, FillRule::Winding, tf(), None);
    }
}

fn draw_wave(pm: &mut PixmapMut, w: &Wave, wf: f32, hf: f32) {
    let mut pb = PathBuilder::new();
    for i in 0..=320 {
        let x = i as f64 / 320.0;
        let (px, py) = (x as f32 * wf, (w.y + w.amp * (2.0 * PI * w.freq * x + w.phase).sin()) as f32 * hf);
        if i == 0 { pb.move_to(px, py) } else { pb.line_to(px, py) }
    }
    let Some(p) = pb.finish() else { return };
    let a = w.alpha.unwrap_or(1.0);
    let width = w.width as f32 * wf;
    if w.glow.unwrap_or(false) {
        round_stroke(pm, Some(p.clone()), col(&w.color, a * 0.15), width * 6.0);
        round_stroke(pm, Some(p.clone()), col(&w.color, a * 0.3), width * 2.5);
    }
    round_stroke(pm, Some(p), col(&w.color, a), width.max(1.0));
}

fn draw_meteor(pm: &mut PixmapMut, m: &Meteor, wf: f32, hf: f32, alpha: f64) {
    let (hx, hy) = (m.x as f32 * wf, m.y as f32 * hf);
    let a = m.angle.to_radians() as f32;
    let len = m.len as f32 * wf;
    let (tx, ty) = (hx - a.cos() * len, hy - a.sin() * len);
    let w = m.width as f32 * wf;
    let (nx, ny) = (-a.sin() * w / 2.0, a.cos() * w / 2.0);
    if let Some(p) = poly(&[(tx, ty), (hx + nx, hy + ny), (hx - nx, hy - ny)]) {
        if let Some(g) = LinearGradient::new(Point::from_xy(tx, ty), Point::from_xy(hx, hy),
            vec![GradientStop::new(0.0, col(&m.color, 0.0)), GradientStop::new(1.0, col(&m.color, 0.9 * alpha))], SpreadMode::Pad, Transform::identity()) {
            pm.fill_path(&p, &Paint { shader: g, anti_alias: true, ..Default::default() }, FillRule::Winding, tf(), None);
        }
    }
    radial(pm, hx, hy, w * 3.0, vec![GradientStop::new(0.0, col("#FFFFFF", 0.9 * alpha)), GradientStop::new(1.0, col(&m.color, 0.0))], None);
}

fn draw_grid(pm: &mut PixmapMut, g: &Grid, wf: f32, hf: f32, horizontals: bool) {
    let hy = g.horizon as f32 * hf;
    if let Some(r) = Rect::from_xywh(0.0, hy, wf, hf - hy) {
        let paint = Paint { shader: vgrad(hy, hf, stops(&g.floor)), ..Default::default() };
        pm.fill_rect(r, &paint, tf(), None);
    }
    let mut pb = PathBuilder::new();
    for i in -12..=12 {
        pb.move_to(wf / 2.0 + i as f32 * wf * 0.02, hy);
        pb.line_to(wf / 2.0 + i as f32 * wf * 0.16, hf);
    }
    if horizontals {
        for k in 1..=14 {
            let t = (k as f32 / 14.0).powf(2.2);
            pb.move_to(0.0, hy + (hf - hy) * t);
            pb.line_to(wf, hy + (hf - hy) * t);
        }
    }
    stroke(pm, pb.finish(), col(&g.color, g.alpha), (wf / 900.0).max(1.0));
    if let Some(r) = Rect::from_xywh(0.0, hy - hf * 0.02, wf, hf * 0.05) {
        let paint = Paint { shader: vgrad(hy - hf * 0.02, hy + hf * 0.03, vec![GradientStop::new(0.0, col(&g.color, 0.0)), GradientStop::new(0.5, col(&g.color, 0.55)), GradientStop::new(1.0, col(&g.color, 0.0))]), ..Default::default() };
        pm.fill_rect(r, &paint, tf(), None);
    }
}

fn draw_alien(pm: &mut PixmapMut, a: &Alien, wf: f32, hf: f32) {
    let (x, y, s) = (a.x as f32 * wf, a.y as f32 * hf, a.s as f32 * wf);
    let c = col(&a.color, 1.0);
    fill(pm, oval(x - s * 0.35, y, s * 0.7, s * 0.9), c);
    fill(pm, oval(x - s * 0.5, y - s * 0.75, s, s * 0.85), c);
    let mut pb = PathBuilder::new();
    pb.move_to(x - s * 0.2, y - s * 0.7); pb.line_to(x - s * 0.32, y - s * 1.05);
    pb.move_to(x + s * 0.2, y - s * 0.7); pb.line_to(x + s * 0.32, y - s * 1.05);
    stroke(pm, pb.finish(), c, (s * 0.06).max(1.0));
    fill(pm, oval(x - s * 0.4, y - s * 1.14, s * 0.16, s * 0.16), c);
    fill(pm, oval(x + s * 0.24, y - s * 1.14, s * 0.16, s * 0.16), c);
    fill(pm, oval(x - s * 0.32, y - s * 0.48, s * 0.24, s * 0.3), col("#141A1F", 1.0));
    fill(pm, oval(x + s * 0.08, y - s * 0.48, s * 0.24, s * 0.3), col("#141A1F", 1.0));
}

/// Demultiplied RGBA bytes (what image consumers expect).
pub fn to_rgba(pm: &Pixmap) -> Vec<u8> {
    pm.pixels()
        .iter()
        .flat_map(|p| {
            let c = p.demultiply();
            [c.red(), c.green(), c.blue(), c.alpha()]
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;
    /// Every scene renders; with CPOMO_SCENE_DIR set, also writes PNG previews there.
    #[test]
    fn all_scenes_render() {
        let dir = std::env::var("CPOMO_SCENE_DIR").ok();
        for s in scenes() {
            let pm = render(&s, 800, 450);
            assert_eq!(pm.width(), 800);
            if let Some(d) = &dir {
                image::save_buffer(format!("{d}/{}.png", s.id), &to_rgba(&pm), 800, 450, image::ExtendedColorType::Rgba8).unwrap();
            }
            // A frame 5 s into the animation: still picture with the moving layer on top.
            let back = render_back(&s, 800, 450);
            let mv = render_front(&s, Anim { t: 5.0, tp: 5.0, k: 1.0 }, 800, 450);
            let near = PixmapPaint { quality: FilterQuality::Nearest, ..Default::default() };
            let mut still = Pixmap::new(800, 450).unwrap();
            still.draw_pixmap(0, 0, back.as_ref(), &near, Transform::from_scale(800.0 / back.width() as f32, 450.0 / back.height() as f32), None);
            still.draw_pixmap(0, 0, mv.as_ref(), &near, Transform::from_scale(800.0 / mv.width() as f32, 450.0 / mv.height() as f32), None);
            if let Some(d) = &dir {
                image::save_buffer(format!("{d}/{}-t5.png", s.id), &to_rgba(&still), 800, 450, image::ExtendedColorType::Rgba8).unwrap();
            }
        }
    }
}

#[cfg(test)]
mod bench {
    use super::*;

    fn cpu_secs() -> f64 {
        let out = std::process::Command::new("ps").args(["-o", "time=", "-p", &std::process::id().to_string()]).output().unwrap();
        let t = String::from_utf8_lossy(&out.stdout).trim().to_string();
        t.split(':').fold(0.0, |acc, p| acc * 60.0 + p.parse::<f64>().unwrap_or(0.0))
    }

    /// The pre-1.9.2 way: new scoped threads for every frame.
    fn paint_scoped(data: &mut [u8], w: u32, h: u32, body: impl Fn(&mut PixmapMut, f32, f32) + Sync) {
        let threads = std::thread::available_parallelism().map(|n| n.get()).unwrap_or(4);
        let bands = if h < 128 { 1 } else { ((h / 48) as usize).clamp(1, threads * 2) };
        let band_h = (h as usize).div_ceil(bands);
        let row = w as usize * 4;
        let body = &body;
        std::thread::scope(|sc| {
            for (b, chunk) in data.chunks_mut(band_h * row).enumerate() {
                sc.spawn(move || {
                    chunk.fill(0);
                    let bh = (chunk.len() / row) as u32;
                    OFFSET.with(|o| o.set((b * band_h) as f32));
                    if let Some(mut p) = PixmapMut::from_bytes(chunk, w, bh) { body(&mut p, w as f32, h as f32); }
                    OFFSET.with(|o| o.set(0.0));
                });
            }
        });
    }

    /// CPU time and wall time per frame: fixed strip pool vs threads per frame (same process, alternating).
    #[test]
    #[ignore]
    fn frame_cpu() {
        let (w, h) = (2640u32, 1654u32);
        let mut buf = vec![0u8; (w * h * 4) as usize];
        let ids = ["misty_lake", "aurora_borealis", "midnight_tokyo", "under_ocean"];
        let mut tot = [(0.0, 0.0); 2];
        let strips = std::env::var("CPOMO_STRIPS").ok().and_then(|v| v.parse().ok()).unwrap_or(0);
        for round in 0..3 {
            for (m, name) in ["pool", "scoped"].iter().enumerate() {
                let (c0, t0) = (cpu_secs(), std::time::Instant::now());
                let mut n = 0;
                for id in ids {
                    let s = scene(id).unwrap();
                    for k in 0..40 {
                        let a = Anim { t: 3.0 + k as f64 / 60.0, tp: 3.0 + k as f64 / 60.0, k: 1.0 };
                        if m == 0 { render_front_into(Some(s), a, &mut buf, w, h, strips) } else { paint_scoped(&mut buf, w, h, |pm, wf, hf| draw_front(pm, s, a, wf, hf)) }
                        n += 1;
                    }
                }
                let (cpu, wall) = ((cpu_secs() - c0) * 1000.0 / n as f64, t0.elapsed().as_secs_f64() * 1000.0 / n as f64);
                tot[m].0 += cpu; tot[m].1 += wall;
                println!("round {round} {name}: cpu {cpu:.1} ms/frame, wall {wall:.1} ms/frame");
            }
        }
        println!("avg pool cpu {:.1} wall {:.1} | scoped cpu {:.1} wall {:.1}", tot[0].0 / 3.0, tot[0].1 / 3.0, tot[1].0 / 3.0, tot[1].1 / 3.0);
    }

    #[test]
    #[ignore]
    fn frame_cost() {
        for id in ["misty_lake", "morning_pines", "aurora_borealis", "rainy_window", "midnight_tokyo", "under_ocean", "coral_reef_night", "pcb_midnight"] {
            let s = super::scenes().into_iter().find(|s| s.id == id).unwrap();
            let t0 = std::time::Instant::now();
            let _ = super::render_back(&s, 2560, 1440);
            let still = t0.elapsed();
            let t1 = std::time::Instant::now();
            for k in 0..5 { let _ = super::render_front(&s, super::Anim { t: 3.0 + k as f64 * 0.1, tp: 3.0, k: 1.0 }, 2560, 1440); }
            println!("{id}: back {:?}, front {:?}/frame", still, t1.elapsed() / 5);
        }
    }
}
