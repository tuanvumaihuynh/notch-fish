import AVFoundation

/// All game sounds, synthesized at runtime (no asset files).
enum SFX: Hashable {
    case cast, splash, bite, tick, hit, perfect, miss, escape
    case catchFanfare(Rarity)
    case gachaPull
    case gachaReveal(Rarity)
    case coin, augment, boss, runEnd, click
}

final class Sound {
    static let shared = Sound()

    private let engine = AVAudioEngine()
    private var players: [AVAudioPlayerNode] = []
    private var nextPlayer = 0
    private let format: AVAudioFormat
    private var cache: [SFX: AVAudioPCMBuffer] = [:]
    private var idleWork: DispatchWorkItem?

    /// Master volume (office-friendly default).
    var volume: Float = 0.45 { didSet { engine.mainMixerNode.outputVolume = volume } }

    private init() {
        format = AVAudioFormat(standardFormatWithSampleRate: Synth.sampleRate, channels: 1)!
        for _ in 0..<6 {
            let p = AVAudioPlayerNode()
            engine.attach(p)
            engine.connect(p, to: engine.mainMixerNode, format: format)
            players.append(p)
        }
        engine.mainMixerNode.outputVolume = volume
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine,
                                               queue: .main) { [weak self] _ in
            self?.engine.stop() // restarts lazily on next play (e.g. headphones plugged in)
        }
    }

    func play(_ sfx: SFX) {
        guard AppSettings.shared.soundOn else { return }
        guard Thread.isMainThread else { DispatchQueue.main.async { self.play(sfx) }; return }
        let buf = buffer(for: sfx)
        if !engine.isRunning {
            engine.prepare()
            do { try engine.start() } catch { return }
        }
        let p = players[nextPlayer]
        nextPlayer = (nextPlayer + 1) % players.count
        p.scheduleBuffer(buf, at: nil, options: .interrupts, completionHandler: nil)
        if !p.isPlaying { p.play() }
        scheduleIdlePause()
    }

    /// Pause the engine when quiet so it costs ~0 CPU.
    private func scheduleIdlePause() {
        idleWork?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.engine.pause() }
        idleWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 4, execute: w)
    }

    private func buffer(for sfx: SFX) -> AVAudioPCMBuffer {
        if let b = cache[sfx] { return b }
        let b = Sound.render(sfx).buffer(format: format)
        cache[sfx] = b
        return b
    }

    // MARK: Sound design

    private static func note(_ semitonesFromA4: Double) -> Double { 440 * pow(2, semitonesFromA4 / 12) }
    private static let c5 = 3.0  // semitones from A4

    private static func render(_ sfx: SFX) -> Synth {
        switch sfx {
        case .cast:
            var s = Synth(0.25)
            s.noise(0, 0.22, vol: 0.18, cutoff: 0.05, to: 0.35, shape: .bell)
            return s
        case .splash:
            var s = Synth(0.25)
            s.tone(0, 0.09, 700, to: 160, vol: 0.28)
            s.noise(0.01, 0.2, vol: 0.14, cutoff: 0.25, to: 0.05)
            return s
        case .bite:
            var s = Synth(0.16)
            s.tone(0, 0.06, 880, wave: .square, vol: 0.07)
            s.tone(0.07, 0.08, 1320, wave: .square, vol: 0.07)
            return s
        case .tick:
            var s = Synth(0.03)
            s.tone(0, 0.012, 2400, wave: .triangle, vol: 0.12)
            return s
        case .click:
            var s = Synth(0.04)
            s.tone(0, 0.02, 1800, wave: .triangle, vol: 0.1)
            s.noise(0, 0.01, vol: 0.05, cutoff: 0.6, highpass: true)
            return s
        case .hit:
            var s = Synth(0.12)
            s.tone(0, 0.08, 660, to: 990, wave: .triangle, vol: 0.22)
            s.noise(0, 0.02, vol: 0.08, cutoff: 0.5, highpass: true)
            return s
        case .perfect:
            var s = Synth(0.45)
            let steps: [Double] = [0, 4, 7, 12]
            for (i, st) in steps.enumerated() {
                s.tone(Double(i) * 0.045, 0.25, note(c5 + 12 + st), wave: .triangle, vol: 0.13)
                s.tone(Double(i) * 0.045, 0.25, note(c5 + 24 + st), vol: 0.04)
            }
            return s
        case .miss:
            var s = Synth(0.18)
            s.tone(0, 0.16, 240, to: 110, wave: .square, vol: 0.06)
            return s
        case .escape:
            var s = Synth(0.4)
            s.noise(0, 0.03, vol: 0.2, cutoff: 0.7, highpass: true)
            s.tone(0.02, 0.3, 420, to: 70, vol: 0.18)
            s.noise(0.05, 0.25, vol: 0.08, cutoff: 0.15, to: 0.03)
            return s
        case .catchFanfare(let r):
            let count = 2 + r.rawValue
            let scale: [Double] = [0, 4, 7, 12, 16, 19, 24]
            let root = c5 + Double(r.rawValue) * 2
            let gap = 0.065
            var s = Synth(Double(count) * gap + (r >= .legendary ? 1.1 : 0.4))
            s.tone(0, 0.08, 500, to: 1200, vol: 0.1) // yank whoosh-ish
            for i in 0..<count {
                let f = note(root + scale[i])
                s.tone(0.05 + Double(i) * gap, 0.22, f, wave: .triangle, vol: 0.16)
                s.tone(0.05 + Double(i) * gap, 0.22, f * 2, vol: 0.05)
            }
            if r >= .epic {
                let end = 0.05 + Double(count) * gap
                for st in [0.0, 4, 7] {
                    s.tone(end, r >= .legendary ? 0.9 : 0.35, note(root + 12 + st), vol: 0.07, vibrato: 0.004)
                }
                s.noise(end, r >= .legendary ? 0.8 : 0.3, vol: 0.04, cutoff: 0.8, highpass: true, shape: .bell)
            }
            return s
        case .gachaPull:
            var s = Synth(0.65)
            s.tone(0, 0.6, 180, to: 900, wave: .triangle, vol: 0.12, vibrato: 0.02)
            s.noise(0, 0.6, vol: 0.05, cutoff: 0.05, to: 0.5, shape: .bell)
            return s
        case .gachaReveal(let r):
            let root = c5 + Double(r.rawValue - 2) * 3
            var s = Synth(r >= .legendary ? 1.3 : 0.7)
            let chord: [Double] = r >= .legendary ? [0, 4, 7, 11, 14] : r == .epic ? [0, 4, 7, 12] : [0, 7]
            for (i, st) in chord.enumerated() {
                s.tone(Double(i) * 0.03, r >= .legendary ? 1.2 : 0.6, note(root + st), wave: .triangle, vol: 0.11, vibrato: 0.003)
            }
            if r >= .epic { s.noise(0, 0.5, vol: 0.05, cutoff: 0.85, highpass: true, shape: .bell) }
            return s
        case .coin:
            var s = Synth(0.3)
            s.tone(0, 0.06, note(c5 + 11), wave: .square, vol: 0.06)       // B5
            s.tone(0.06, 0.22, note(c5 + 16), wave: .square, vol: 0.06)    // E6
            return s
        case .augment:
            var s = Synth(0.8)
            let steps: [Double] = [0, 3, 7, 10, 14]
            for (i, st) in steps.enumerated() {
                s.tone(Double(i) * 0.07, 0.4, note(c5 + st), vol: 0.12, vibrato: 0.006)
            }
            s.noise(0.2, 0.5, vol: 0.03, cutoff: 0.9, highpass: true, shape: .bell)
            return s
        case .boss:
            var s = Synth(1.1)
            s.tone(0, 1.0, 55, to: 45, vol: 0.4)
            s.tone(0, 1.0, 82, to: 70, wave: .saw, vol: 0.05)
            s.noise(0, 1.0, vol: 0.1, cutoff: 0.02, shape: .bell)
            return s
        case .runEnd:
            var s = Synth(1.0)
            let seq: [(Double, Double)] = [(0, 0), (0.12, 4), (0.24, 7), (0.36, 12)]
            for (t, st) in seq {
                s.tone(t, t == 0.36 ? 0.6 : 0.14, note(c5 + st), wave: .triangle, vol: 0.15)
                s.tone(t, t == 0.36 ? 0.6 : 0.14, note(c5 + st - 12), vol: 0.06)
            }
            return s
        }
    }
}

/// Minimal mono synthesizer writing into a float sample array.
struct Synth {
    static let sampleRate = 44100.0
    enum Wave { case sine, square, triangle, saw }
    enum Shape { case decay, bell }

    var s: [Float]

    init(_ duration: Double) {
        s = [Float](repeating: 0, count: max(1, Int(duration * Synth.sampleRate)))
    }

    mutating func tone(_ t0: Double, _ dur: Double, _ f0: Double, to f1: Double? = nil, wave: Wave = .sine,
                       vol: Float = 0.3, attack: Double = 0.004, vibrato: Double = 0) {
        let sr = Synth.sampleRate
        let start = Int(t0 * sr), n = Int(dur * sr)
        let k = 4.0 / max(0.001, dur - attack)
        var phase = 0.0
        for i in 0..<n {
            let idx = start + i
            if idx >= s.count { break }
            let t = Double(i) / sr
            var f = f1.map { f0 * pow($0 / f0, t / dur) } ?? f0
            if vibrato > 0 { f *= 1 + vibrato * sin(2 * .pi * 6 * t) }
            phase += f / sr
            let p = phase - floor(phase)
            let v: Double
            switch wave {
            case .sine: v = sin(2 * .pi * p)
            case .square: v = p < 0.5 ? 1 : -1
            case .triangle: v = 4 * abs(p - 0.5) - 1
            case .saw: v = 2 * p - 1
            }
            let env = t < attack ? t / attack : exp(-(t - attack) * k)
            let tail = min(1, Double(n - i) / (0.004 * sr))
            s[idx] += Float(v * env * tail) * vol
        }
    }

    /// Filtered noise. `cutoff` is a one-pole coefficient (0...1, higher = brighter), optionally swept.
    mutating func noise(_ t0: Double, _ dur: Double, vol: Float, cutoff: Double, to cutoff1: Double? = nil,
                        highpass: Bool = false, shape: Shape = .decay) {
        let sr = Synth.sampleRate
        let start = Int(t0 * sr), n = Int(dur * sr)
        var lp = 0.0
        var rng = SystemRandomNumberGenerator()
        for i in 0..<n {
            let idx = start + i
            if idx >= s.count { break }
            let t = Double(i) / Double(n)
            let a = cutoff1.map { cutoff + ($0 - cutoff) * t } ?? cutoff
            let x = Double.random(in: -1...1, using: &rng)
            lp += a * (x - lp)
            let v = highpass ? x - lp : lp
            let env: Double
            switch shape {
            case .decay: env = (i < 40 ? Double(i) / 40 : 1) * exp(-t * 5)
            case .bell: env = sin(.pi * t)
            }
            s[idx] += Float(v * env) * vol
        }
    }

    func buffer(format: AVAudioFormat) -> AVAudioPCMBuffer {
        let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(s.count))!
        b.frameLength = AVAudioFrameCount(s.count)
        let ch = b.floatChannelData![0]
        for i in 0..<s.count { ch[i] = tanhf(s[i]) } // soft clip
        return b
    }
}
