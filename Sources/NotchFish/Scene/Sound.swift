import AVFoundation

/// All game sounds, synthesized at runtime (no asset files). Soft and office-friendly.
enum SFX: Hashable {
    case cast              // soft whoosh as the line goes out
    case plop              // bobber lands
    case catchChime(Rarity)
    case luckyStart        // warm shimmer
    case luckyClaim        // sparkle
    case miss              // soft splash
    case coin              // upgrade bought
    case click             // generic UI click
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
    var volume: Float = 0.32 { didSet { engine.mainMixerNode.outputVolume = volume } }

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
            var s = Synth(0.3)
            s.noise(0, 0.26, vol: 0.10, cutoff: 0.04, to: 0.22, shape: .bell)
            return s
        case .plop:
            var s = Synth(0.22)
            s.tone(0, 0.11, 520, to: 180, vol: 0.20)
            s.noise(0.01, 0.14, vol: 0.05, cutoff: 0.18, to: 0.04)
            return s
        case .catchChime(let r):
            // Soft marimba-ish arpeggio; rarer fish get a longer, higher, airier phrase.
            let count = 2 + min(r.rawValue, 3)
            let scale: [Double] = [0, 7, 12, 16, 19]
            let root = c5 + Double(r.rawValue) * 2
            let gap = 0.075
            var s = Synth(Double(count) * gap + (r >= .epic ? 1.0 : 0.5))
            for i in 0..<count {
                let f = note(root + scale[i])
                s.tone(Double(i) * gap, 0.35, f, vol: 0.14)
                s.tone(Double(i) * gap, 0.12, f * 2, wave: .triangle, vol: 0.025)
            }
            if r >= .epic {
                let end = Double(count) * gap
                for st in [12.0, 16, 19] { s.tone(end, 0.8, note(root + st), vol: 0.035, vibrato: 0.004) }
                s.noise(end, 0.6, vol: 0.015, cutoff: 0.85, highpass: true, shape: .bell)
            }
            return s
        case .luckyStart:
            var s = Synth(1.1)
            for (i, st) in [0.0, 4, 7, 11].enumerated() {
                s.tone(Double(i) * 0.09, 0.9, note(c5 + 12 + st), vol: 0.045, attack: 0.08, vibrato: 0.005)
            }
            s.noise(0, 1.0, vol: 0.012, cutoff: 0.9, highpass: true, shape: .bell)
            return s
        case .luckyClaim:
            var s = Synth(0.6)
            for (i, st) in [0.0, 7, 12, 19, 24].enumerated() {
                s.tone(Double(i) * 0.035, 0.3, note(c5 + 12 + st), wave: .triangle, vol: 0.07)
            }
            s.noise(0.05, 0.4, vol: 0.02, cutoff: 0.9, highpass: true, shape: .bell)
            return s
        case .miss:
            var s = Synth(0.35)
            s.noise(0, 0.3, vol: 0.07, cutoff: 0.2, to: 0.03)
            s.tone(0.02, 0.18, 300, to: 140, vol: 0.06)
            return s
        case .coin:
            var s = Synth(0.3)
            s.tone(0, 0.07, note(c5 + 11), wave: .triangle, vol: 0.09)
            s.tone(0.06, 0.22, note(c5 + 16), wave: .triangle, vol: 0.09)
            return s
        case .click:
            var s = Synth(0.04)
            s.tone(0, 0.02, 1800, wave: .triangle, vol: 0.06)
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
