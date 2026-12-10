//! Procedural focus backgrounds (shared/scenes.json) rendered with tiny-skia.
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
}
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
    pub sky: [String; 2],
    pub stars: bool,
    pub sun: Option<Sun>,
    pub ridges: Vec<Ridge>,
    pub water: Option<Water>,
    pub mist: Vec<Mist>,
}
#[derive(Deserialize)]
struct File {
    presets: Vec<Preset>,
    scenes: Vec<Scene>,
}

pub fn presets() -> Vec<Preset> {
    serde_json::from_str::<File>(SCENES_JSON).unwrap().presets
}
pub fn scenes() -> Vec<Scene> {
    serde_json::from_str::<File>(SCENES_JSON).unwrap().scenes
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

/// Render a scene to an RGBA8 (premultiplied → demultiplied) pixel buffer.
pub fn render(scene: &Scene, w: u32, h: u32) -> Pixmap {
    let mut pm = Pixmap::new(w, h).unwrap();
    let (wf, hf) = (w as f32, h as f32);
    let full = Rect::from_xywh(0.0, 0.0, wf, hf).unwrap();
    let mut paint = Paint { anti_alias: true, ..Default::default() };

    paint.shader = vgrad(0.0, hf, vec![GradientStop::new(0.0, col(&scene.sky[0], 1.0)), GradientStop::new(1.0, col(&scene.sky[1], 1.0))]);
    pm.fill_rect(full, &paint, Transform::identity(), None);

    if scene.stars {
        for i in 0..140 {
            let x = hash(i as f64, 1.0) as f32 * wf;
            let y = hash(i as f64, 2.0) as f32 * hf * 0.55;
            let r = (0.6 + hash(i as f64, 3.0) * 1.2) as f32 * (wf / 1600.0);
            paint.shader = Shader::SolidColor(col("#FFFFFF", 0.35 + hash(i as f64, 4.0) * 0.5));
            if let Some(p) = PathBuilder::from_circle(x, y, r.max(0.5)) {
                pm.fill_path(&p, &paint, FillRule::Winding, Transform::identity(), None);
            }
        }
    }

    if let Some(sun) = &scene.sun {
        let (cx, cy, r) = (sun.x as f32 * wf, sun.y as f32 * hf, sun.r as f32 * wf);
        if let Some(g) = RadialGradient::new(
            Point::from_xy(cx, cy),
            Point::from_xy(cx, cy),
            r * 6.0,
            vec![GradientStop::new(0.0, col(&sun.color, sun.glow)), GradientStop::new(1.0, col(&sun.color, 0.0))],
            SpreadMode::Pad,
            Transform::identity(),
        ) {
            paint.shader = g;
            pm.fill_rect(full, &paint, Transform::identity(), None);
        }
        paint.shader = Shader::SolidColor(col(&sun.color, 1.0));
        if let Some(p) = PathBuilder::from_circle(cx, cy, r) {
            pm.fill_path(&p, &paint, FillRule::Winding, Transform::identity(), None);
        }
    }

    // Layering rule (same in the Swift app): mist with y < first ridge base goes
    // behind all ridges; after ridge i, draw mist with base_i <= y < base_{i+1};
    // water is drawn just before the first ridge whose base is below the waterline.
    let water_y = scene.water.as_ref().map(|w| w.y).unwrap_or(2.0);
    let mut water_drawn = false;
    let first_base = scene.ridges.first().map(|r| r.base).unwrap_or(1.0);
    for m in scene.mist.iter().filter(|m| m.y < first_base) {
        draw_mist(&mut pm, m, wf, hf);
    }
    for (ri, ridge) in scene.ridges.iter().enumerate() {
        if !water_drawn && ridge.base > water_y {
            draw_water(&mut pm, scene, wf, hf);
            water_drawn = true;
        }
        draw_ridge(&mut pm, ridge, wf, hf);
        let next_base = scene.ridges.get(ri + 1).map(|r| r.base).unwrap_or(9.0);
        for m in scene.mist.iter().filter(|m| m.y >= ridge.base && m.y < next_base) {
            draw_mist(&mut pm, m, wf, hf);
        }
    }
    if !water_drawn && scene.water.is_some() {
        draw_water(&mut pm, scene, wf, hf);
    }
    pm
}

fn draw_water(pm: &mut Pixmap, scene: &Scene, wf: f32, hf: f32) {
    if let Some(w) = &scene.water {
        let y = w.y as f32 * hf;
        let mut paint = Paint { anti_alias: true, ..Default::default() };
        paint.shader = vgrad(y, hf, vec![GradientStop::new(0.0, col(&w.top, 1.0)), GradientStop::new(1.0, col(&w.bottom, 1.0))]);
        if let Some(r) = Rect::from_xywh(0.0, y, wf, hf - y) {
            pm.fill_rect(r, &paint, Transform::identity(), None);
        }
        paint.shader = Shader::SolidColor(col("#FFFFFF", 0.18));
        for i in 0..18 {
            let yy = y + (hf - y) * hash(i as f64, 9.0) as f32;
            let xx = wf * hash(i as f64, 10.0) as f32;
            let len = wf * (0.05 + 0.12 * hash(i as f64, 11.0) as f32);
            if let Some(r) = Rect::from_xywh(xx, yy, len, (hf / 600.0).max(1.0)) {
                pm.fill_rect(r, &paint, Transform::identity(), None);
            }
        }
    }
}

fn draw_ridge(pm: &mut Pixmap, r: &Ridge, wf: f32, hf: f32) {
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
            pb.move_to(((x - half) * wf as f64) as f32, (base * hf as f64) as f32);
            pb.line_to((x * wf as f64) as f32, ((base - th) * hf as f64) as f32);
            pb.line_to(((x + half) * wf as f64) as f32, (base * hf as f64) as f32);
            pb.close();
        }
    }
    if let Some(p) = pb.finish() {
        let paint = Paint { shader: Shader::SolidColor(col(&r.color, 1.0)), anti_alias: true, ..Default::default() };
        pm.fill_path(&p, &paint, FillRule::Winding, Transform::identity(), None);
    }
}

fn draw_mist(pm: &mut Pixmap, m: &Mist, wf: f32, hf: f32) {
    let y0 = (m.y - m.h / 2.0) as f32 * hf;
    let y1 = (m.y + m.h / 2.0) as f32 * hf;
    let mut paint = Paint::default();
    paint.shader = vgrad(
        y0,
        y1,
        vec![
            GradientStop::new(0.0, col(&m.color, 0.0)),
            GradientStop::new(0.5, col(&m.color, m.alpha)),
            GradientStop::new(1.0, col(&m.color, 0.0)),
        ],
    );
    if let Some(r) = Rect::from_xywh(0.0, y0, wf, y1 - y0) {
        pm.fill_rect(r, &paint, Transform::identity(), None);
    }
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
