// Synthesised alarms and soundscapes (same recipes as windows/src/audio.rs).
import AVFoundation
import Foundation

public enum AudioCatalog {
    public static let alarms: [(String, String)] = [("bell", "Bell"), ("soft_chime", "Soft Chime"), ("digital", "Digital"), ("woodblock", "Woodblock"), ("none", "None")]
    public static let noises: [(String, String)] = [("none", "Off"), ("rain", "Rain"), ("forest", "Forest"), ("cafe", "Café"), ("brown", "Brown noise"), ("white", "White noise")]
}

let SR: Double = 44_100

func chimeSamples(_ name: String) -> [Float] {
    var out: [Float] = []
    func note(_ at: Double, _ freq: Double, _ partials: [(Double, Double)], _ decay: Double, _ len: Double) {
        let start = Int(at * SR), n = Int(len * SR)
        if out.count < start + n { out += [Float](repeating: 0, count: start + n - out.count) }
        for i in 0..<n {
            let t = Double(i) / SR
            let env = min(t / 0.005, 1) * exp(-t / decay)
            var s = 0.0
            for (m, a) in partials { s += a * sin(2 * .pi * freq * m * t) }
            out[start + i] += Float(s * env)
        }
    }
    switch name {
    case "bell": note(0, 660, [(1, 0.6), (2, 0.25), (2.76, 0.18), (5.4, 0.08)], 0.9, 2.6)
    case "soft_chime":
        note(0, 1046.5, [(1, 0.45), (2, 0.08)], 0.6, 1.6)
        note(0.28, 783.99, [(1, 0.45), (2, 0.08)], 0.8, 2.0)
    case "digital":
        for k in 0..<3 {
            let start = Int(Double(k) * 0.22 * SR), n = Int(0.12 * SR)
            if out.count < start + n + 100 { out += [Float](repeating: 0, count: start + n + 100 - out.count) }
            for i in 0..<n { out[start + i] += 0.22 * (sin(2 * .pi * 1000 * Double(i) / SR) >= 0 ? 1 : -1) }
        }
    case "woodblock":
        note(0, 1100, [(1, 0.7), (1.5, 0.3)], 0.05, 0.3)
        note(0.18, 1100, [(1, 0.7), (1.5, 0.3)], 0.05, 0.3)
    default: break
    }
    return out
}

/// Infinite soundscape generator (xorshift noise + simple filters).
final class NoiseGen {
    var kind: String
    var rng: UInt64 = 0x9E3779B97F4A7C15
    var brown: Float = 0, lp: Float = 0, lp2: Float = 0, event: Float = 0, eventFreq: Float = 0, eventPhase: Float = 0, murmur: Float = 0.3
    var t: UInt64 = 0
    init(_ kind: String) { self.kind = kind }

    func rand() -> Float {
        rng ^= rng >> 12; rng ^= rng << 25; rng ^= rng >> 27
        let v = rng &* 0x2545F4914F6CDD1D
        return Float(v >> 40) / Float(1 << 24) * 2 - 1
    }

    func next() -> Float {
        t += 1
        let w = rand()
        let tt = Float(t) / Float(SR)
        let tau = Float.pi * 2
        switch kind {
        case "white": return w * 0.25
        case "brown": brown = (brown + w * 0.02) * 0.998; return brown * 3
        case "rain":
            lp += 0.45 * (w - lp)
            if event <= 0.001 && rand() > 0.9993 { event = 0.5 + 0.5 * abs(rand()) }
            event *= 0.993
            return lp * 0.35 + w * event * 0.25
        case "forest":
            brown = (brown + w * 0.02) * 0.998
            let wind = brown * 2.2 * (0.6 + 0.4 * sin(tt * 0.13 * tau))
            if event <= 0.001 && rand() > 0.99997 { event = 0.25; eventFreq = 2400 + 1600 * abs(rand()) }
            event *= 0.9996; eventFreq *= 1.00002
            eventPhase += eventFreq / Float(SR) * tau
            return wind + event * sin(eventPhase) * (0.5 + 0.5 * sin(tt * 28 * tau))
        case "cafe":
            brown = (brown + w * 0.02) * 0.998
            lp += 0.08 * (w - lp); lp2 += 0.08 * (lp - lp2)
            if t % 2205 == 0 { murmur = min(0.6, max(0.1, murmur + rand() * 0.15)) }
            if event <= 0.001 && rand() > 0.99996 { event = 0.12; eventFreq = 3200 + 1800 * abs(rand()) }
            event *= 0.9992
            eventPhase += eventFreq / Float(SR) * tau
            return brown * 1.6 + lp2 * 6 * murmur + event * sin(eventPhase)
        default: return 0
        }
    }
}

public final class AudioEngine: @unchecked Sendable {
    private let engine = AVAudioEngine()
    private let chimePlayer = AVAudioPlayerNode()
    private var noiseNode: AVAudioSourceNode?
    private var noiseGen: NoiseGen?
    private let format = AVAudioFormat(standardFormatWithSampleRate: SR, channels: 1)!
    private let lock = NSLock()
    private var started = false

    public init() {
        engine.attach(chimePlayer)
        engine.connect(chimePlayer, to: engine.mainMixerNode, format: format)
    }

    private func ensureStarted() {
        if !started { started = (try? engine.start()) != nil }
    }

    public func playChime(_ name: String, volume: Float) {
        let s = chimeSamples(name)
        guard !s.isEmpty, let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(s.count)) else { return }
        buf.frameLength = AVAudioFrameCount(s.count)
        s.withUnsafeBufferPointer { src in buf.floatChannelData![0].update(from: src.baseAddress!, count: s.count) }
        ensureStarted()
        chimePlayer.volume = volume
        chimePlayer.scheduleBuffer(buf, at: nil, options: [])
        chimePlayer.play()
    }

    /// Start/switch/stop ("none") the soundscape.
    public func setNoise(_ kind: String, volume: Float) {
        lock.lock(); defer { lock.unlock() }
        if noiseGen?.kind != kind {
            if let n = noiseNode { engine.detach(n); noiseNode = nil; noiseGen = nil }
            if kind != "none" {
                let gen = NoiseGen(kind)
                let node = AVAudioSourceNode(format: format) { _, _, frames, abl -> OSStatus in
                    let buffers = UnsafeMutableAudioBufferListPointer(abl)
                    for b in buffers {
                        let p = b.mData!.assumingMemoryBound(to: Float.self)
                        for i in 0..<Int(frames) { p[i] = max(-1, min(1, gen.next())) }
                    }
                    return noErr
                }
                engine.attach(node)
                engine.connect(node, to: engine.mainMixerNode, format: format)
                noiseNode = node; noiseGen = gen
                ensureStarted()
            }
        }
        noiseNode?.volume = volume
    }
}
