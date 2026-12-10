//! Synthesised alarm chimes and white-noise soundscapes (no audio files needed).
//! The Swift app uses the same recipes with AVAudioEngine.
use std::sync::mpsc::{channel, Sender};
use std::time::Duration;

pub const SR: u32 = 44_100;
pub const ALARMS: [(&str, &str); 5] = [("bell", "Bell"), ("soft_chime", "Soft Chime"), ("digital", "Digital"), ("woodblock", "Woodblock"), ("none", "None")];
pub const NOISES: [(&str, &str); 6] = [("none", "Off"), ("rain", "Rain"), ("forest", "Forest"), ("cafe", "Café"), ("brown", "Brown noise"), ("white", "White noise")];

/// Render an alarm into mono f32 samples.
pub fn chime(name: &str) -> Vec<f32> {
    let note = |out: &mut Vec<f32>, at: f32, freq: f32, partials: &[(f32, f32)], decay: f32, len: f32| {
        let start = (at * SR as f32) as usize;
        let n = (len * SR as f32) as usize;
        if out.len() < start + n {
            out.resize(start + n, 0.0);
        }
        for i in 0..n {
            let t = i as f32 / SR as f32;
            let attack = (t / 0.005).min(1.0);
            let env = attack * (-t / decay).exp();
            let s: f32 = partials.iter().map(|(m, a)| a * (2.0 * std::f32::consts::PI * freq * m * t).sin()).sum();
            out[start + i] += s * env;
        }
    };
    let mut out = Vec::new();
    match name {
        "bell" => note(&mut out, 0.0, 660.0, &[(1.0, 0.6), (2.0, 0.25), (2.76, 0.18), (5.4, 0.08)], 0.9, 2.6),
        "soft_chime" => {
            note(&mut out, 0.0, 1046.5, &[(1.0, 0.45), (2.0, 0.08)], 0.6, 1.6);
            note(&mut out, 0.28, 783.99, &[(1.0, 0.45), (2.0, 0.08)], 0.8, 2.0);
        }
        "digital" => {
            for k in 0..3 {
                let start = (k as f32 * 0.22 * SR as f32) as usize;
                let n = (0.12 * SR as f32) as usize;
                out.resize(start + n + 100, 0.0);
                for i in 0..n {
                    let t = i as f32 / SR as f32;
                    let sq = (2.0 * std::f32::consts::PI * 1000.0 * t).sin().signum();
                    out[start + i] += 0.22 * sq;
                }
            }
        }
        "woodblock" => {
            note(&mut out, 0.0, 1100.0, &[(1.0, 0.7), (1.5, 0.3)], 0.05, 0.3);
            note(&mut out, 0.18, 1100.0, &[(1.0, 0.7), (1.5, 0.3)], 0.05, 0.3);
        }
        _ => {}
    }
    out
}

/// Infinite noise generator for a soundscape.
pub struct Noise {
    kind: String,
    rng: u64,
    brown: f32,
    lp: f32,
    lp2: f32,
    t: u64,
    event: f32,
    event_freq: f32,
    event_phase: f32,
    murmur: f32,
}

impl Noise {
    pub fn new(kind: &str) -> Noise {
        Noise { kind: kind.into(), rng: 0x9E3779B97F4A7C15, brown: 0.0, lp: 0.0, lp2: 0.0, t: 0, event: 0.0, event_freq: 0.0, event_phase: 0.0, murmur: 0.3 }
    }
    fn rand(&mut self) -> f32 {
        // xorshift64*
        self.rng ^= self.rng >> 12;
        self.rng ^= self.rng << 25;
        self.rng ^= self.rng >> 27;
        let v = self.rng.wrapping_mul(0x2545F4914F6CDD1D);
        ((v >> 40) as f32 / (1u64 << 24) as f32) * 2.0 - 1.0
    }
    pub fn next_sample(&mut self) -> f32 {
        self.t += 1;
        let w = self.rand();
        let t = self.t as f32 / SR as f32;
        match self.kind.as_str() {
            "white" => w * 0.25,
            "brown" => {
                self.brown = (self.brown + w * 0.02) * 0.998;
                self.brown * 3.0
            }
            "rain" => {
                self.lp += 0.45 * (w - self.lp);
                if self.event <= 0.001 && self.rand() > 0.9993 {
                    self.event = 0.5 + 0.5 * self.rand().abs();
                }
                self.event *= 0.993;
                self.lp * 0.35 + w * self.event * 0.25
            }
            "forest" => {
                self.brown = (self.brown + w * 0.02) * 0.998;
                let wind = self.brown * 2.2 * (0.6 + 0.4 * (t * 0.13 * std::f32::consts::TAU).sin());
                if self.event <= 0.001 && self.rand() > 0.99997 {
                    self.event = 0.25;
                    self.event_freq = 2400.0 + 1600.0 * self.rand().abs();
                }
                self.event *= 0.9996;
                self.event_freq *= 1.00002;
                self.event_phase += self.event_freq / SR as f32 * std::f32::consts::TAU;
                let chirp = self.event * self.event_phase.sin() * (0.5 + 0.5 * (t * 28.0 * std::f32::consts::TAU).sin());
                wind + chirp
            }
            "cafe" => {
                self.brown = (self.brown + w * 0.02) * 0.998;
                self.lp += 0.08 * (w - self.lp);
                self.lp2 += 0.08 * (self.lp - self.lp2);
                if self.t % 2205 == 0 {
                    self.murmur = (self.murmur + self.rand() * 0.15).clamp(0.1, 0.6);
                }
                if self.event <= 0.001 && self.rand() > 0.99996 {
                    self.event = 0.12;
                    self.event_freq = 3200.0 + 1800.0 * self.rand().abs();
                }
                self.event *= 0.9992;
                self.event_phase += self.event_freq / SR as f32 * std::f32::consts::TAU;
                self.brown * 1.6 + self.lp2 * 6.0 * self.murmur + self.event * self.event_phase.sin()
            }
            _ => 0.0,
        }
    }
}

struct NoiseSource(Noise);
impl Iterator for NoiseSource {
    type Item = f32;
    fn next(&mut self) -> Option<f32> {
        Some(self.0.next_sample().clamp(-1.0, 1.0))
    }
}
impl rodio::Source for NoiseSource {
    fn current_frame_len(&self) -> Option<usize> {
        None
    }
    fn channels(&self) -> u16 {
        1
    }
    fn sample_rate(&self) -> u32 {
        SR
    }
    fn total_duration(&self) -> Option<Duration> {
        None
    }
}

enum Cmd {
    Chime(String, f32),
    Noise(String, f32),
    Volume(f32),
}

/// Handle to the audio thread (rodio's output stream must stay on one thread).
#[derive(Clone)]
pub struct Audio {
    tx: Option<Sender<Cmd>>,
}

impl Audio {
    pub fn new() -> Audio {
        let (tx, rx) = channel::<Cmd>();
        let ok = std::thread::Builder::new()
            .name("audio".into())
            .spawn(move || {
                let Ok((_stream, handle)) = rodio::OutputStream::try_default() else { return };
                let mut noise: Option<(String, rodio::Sink)> = None;
                let mut chimes: Vec<rodio::Sink> = Vec::new();
                while let Ok(cmd) = rx.recv() {
                    chimes.retain(|s| !s.empty());
                    match cmd {
                        Cmd::Chime(name, vol) => {
                            let samples = chime(&name);
                            if samples.is_empty() {
                                continue;
                            }
                            if let Ok(sink) = rodio::Sink::try_new(&handle) {
                                sink.set_volume(vol);
                                sink.append(rodio::buffer::SamplesBuffer::new(1, SR, samples));
                                chimes.push(sink);
                            }
                        }
                        Cmd::Noise(kind, vol) => {
                            if noise.as_ref().map(|n| n.0 != kind).unwrap_or(true) {
                                if let Some((_, s)) = noise.take() {
                                    s.stop();
                                }
                                if kind != "none" {
                                    if let Ok(sink) = rodio::Sink::try_new(&handle) {
                                        sink.append(NoiseSource(Noise::new(&kind)));
                                        noise = Some((kind, sink));
                                    }
                                }
                            }
                            if let Some((_, s)) = &noise {
                                s.set_volume(vol);
                            }
                        }
                        Cmd::Volume(vol) => {
                            if let Some((_, s)) = &noise {
                                s.set_volume(vol);
                            }
                        }
                    }
                }
            })
            .is_ok();
        Audio { tx: ok.then_some(tx) }
    }
    pub fn chime(&self, name: &str, volume: f32) {
        if let Some(tx) = &self.tx {
            let _ = tx.send(Cmd::Chime(name.into(), volume));
        }
    }
    /// Start/switch/stop ("none") the background soundscape.
    pub fn noise(&self, kind: &str, volume: f32) {
        if let Some(tx) = &self.tx {
            let _ = tx.send(Cmd::Noise(kind.into(), volume));
        }
    }
    pub fn noise_volume(&self, volume: f32) {
        if let Some(tx) = &self.tx {
            let _ = tx.send(Cmd::Volume(volume));
        }
    }
}

impl Default for Audio {
    fn default() -> Self {
        Self::new()
    }
}
