import Foundation

/// Offline procedural generation of seamless stereo soundscape loops.
/// Everything is synthesized (no asset files); each loop is generated once on a background queue.
struct StereoLoop {
    var l: [Float]
    var r: [Float]
    var count: Int { l.count }
    init(count: Int) { l = [Float](repeating: 0, count: count); r = l }
}

// MARK: - DSP helpers

/// Deterministic fast RNG (SplitMix64).
struct DRNG {
    var s: UInt64
    init(_ seed: UInt64) { s = seed }
    mutating func next() -> UInt64 {
        s &+= 0x9E3779B97F4A7C15
        var z = s
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
    /// 0..<1
    mutating func uni() -> Double { Double(next() >> 11) / Double(1 << 53) }
    /// -1...1
    mutating func bi() -> Float { Float(uni() * 2 - 1) }
    mutating func range(_ a: Double, _ b: Double) -> Double { a + (b - a) * uni() }
    mutating func chance(_ p: Double) -> Bool { uni() < p }
}

/// RBJ biquad.
struct Biquad {
    var b0: Float = 1, b1: Float = 0, b2: Float = 0, a1: Float = 0, a2: Float = 0
    var x1: Float = 0, x2: Float = 0, y1: Float = 0, y2: Float = 0

    enum Kind { case lowpass, highpass, bandpass }

    init(_ kind: Kind, _ freq: Double, q: Double = 0.707, sr: Double = AmbienceSynth.sr) {
        set(kind, freq, q: q, sr: sr)
    }

    mutating func set(_ kind: Kind, _ freq: Double, q: Double = 0.707, sr: Double = AmbienceSynth.sr) {
        let w = 2 * Double.pi * min(freq, sr * 0.45) / sr
        let cw = cos(w), sw = sin(w), alpha = sw / (2 * q)
        let a0 = 1 + alpha
        var nb0 = 0.0, nb1 = 0.0, nb2 = 0.0
        switch kind {
        case .lowpass: nb0 = (1 - cw) / 2; nb1 = 1 - cw; nb2 = (1 - cw) / 2
        case .highpass: nb0 = (1 + cw) / 2; nb1 = -(1 + cw); nb2 = (1 + cw) / 2
        case .bandpass: nb0 = alpha; nb1 = 0; nb2 = -alpha
        }
        b0 = Float(nb0 / a0); b1 = Float(nb1 / a0); b2 = Float(nb2 / a0)
        a1 = Float(-2 * cw / a0); a2 = Float((1 - alpha) / a0)
    }

    @inline(__always) mutating func process(_ x: Float) -> Float {
        let y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2 = x1; x1 = x; y2 = y1; y1 = y
        return y
    }
}

/// Small Freeverb-style reverb (one channel). Use different `spread` per channel for stereo.
struct Reverb {
    private var combs: [[Float]]
    private var combIdx: [Int]
    private var combStore: [Float]
    private var aps: [[Float]]
    private var apIdx: [Int]
    let feedback: Float
    let damp: Float

    init(spread: Int, room: Float = 0.82, damp: Float = 0.35) {
        let combLens = [1116, 1188, 1277, 1356, 1422, 1491].map { $0 + spread }
        let apLens = [556, 441, 341].map { $0 + spread }
        combs = combLens.map { [Float](repeating: 0, count: $0) }
        combIdx = Array(repeating: 0, count: combLens.count)
        combStore = Array(repeating: 0, count: combLens.count)
        aps = apLens.map { [Float](repeating: 0, count: $0) }
        apIdx = Array(repeating: 0, count: apLens.count)
        feedback = room
        self.damp = damp
    }

    mutating func process(_ x: Float) -> Float {
        let input = x * 0.015
        var out: Float = 0
        for c in 0..<combs.count {
            let i = combIdx[c]
            let y = combs[c][i]
            combStore[c] = y * (1 - damp) + combStore[c] * damp
            combs[c][i] = input + combStore[c] * feedback
            combIdx[c] = (i + 1) % combs[c].count
            out += y
        }
        for a in 0..<aps.count {
            let i = apIdx[a]
            let b = aps[a][i]
            let y = -out + b
            aps[a][i] = out + b * 0.5
            apIdx[a] = (i + 1) % aps[a].count
            out = y
        }
        return out
    }
}

// MARK: - Generators

enum AmbienceSynth {
    static let sr = AudioHub.sampleRate

    static func render(_ style: AmbienceStyle) -> StereoLoop? {
        switch style {
        case .lofi: return lofi()
        case .rain: return rain()
        case .pond: return pond()
        case .off: return nil
        }
    }

    /// Target RMS (linear) per style at ambience volume 1.
    static func targetRMS(_ style: AmbienceStyle) -> Float {
        switch style {
        case .lofi: return 0.126   // ≈ -18 dBFS
        case .rain: return 0.112   // ≈ -19 dBFS
        case .pond: return 0.100   // ≈ -20 dBFS
        case .off: return 0
        }
    }

    // MARK: Shared processing

    /// Run a stateful per-sample processor over a loop twice and keep the second pass,
    /// so the filter state at the loop start equals the state at the loop end (seamless).
    static func looped(_ x: inout [Float], _ process: (Float) -> Float) {
        let n = x.count
        var out = [Float](repeating: 0, count: n)
        x.withUnsafeBufferPointer { src in
            out.withUnsafeMutableBufferPointer { dst in
                for i in 0..<(2 * n) {
                    let y = process(src[i % n])
                    if i >= n { dst[i - n] = y }
                }
            }
        }
        x = out
    }

    static func rms(_ b: StereoLoop) -> Float {
        var acc: Double = 0
        for i in 0..<b.count { acc += Double(b.l[i] * b.l[i] + b.r[i] * b.r[i]) }
        return Float(sqrt(acc / Double(2 * max(1, b.count))))
    }

    /// Normalize to target RMS, then soft-limit peaks.
    static func finish(_ b: inout StereoLoop, rms target: Float) {
        let cur = rms(b)
        guard cur > 0 else { return }
        let g = target / cur
        for i in 0..<b.count {
            b.l[i] = softLimit(b.l[i] * g)
            b.r[i] = softLimit(b.r[i] * g)
        }
    }

    @inline(__always) static func softLimit(_ x: Float) -> Float {
        let a = abs(x)
        if a < 0.7 { return x }
        // smooth knee above 0.7, asymptote at ~0.95
        let over = a - 0.7
        let y = 0.7 + 0.25 * tanhf(over / 0.25)
        return x < 0 ? -y : y
    }

    /// Equal-power crossfade the extra tail (length `x`) into the head, returning a loop of `n` samples.
    static func crossfadeLoop(_ b: StereoLoop, n: Int, x: Int) -> StereoLoop {
        var out = StereoLoop(count: n)
        for i in 0..<n {
            out.l[i] = b.l[i]; out.r[i] = b.r[i]
        }
        for i in 0..<x {
            let t = Float(i) / Float(x)
            let gin = sinf(t * .pi / 2), gout = cosf(t * .pi / 2)
            out.l[i] = b.l[i] * gin + b.l[n + i] * gout
            out.r[i] = b.r[i] * gin + b.r[n + i] * gout
        }
        return out
    }

    /// Round an LFO frequency so it completes a whole number of cycles over the loop.
    static func periodic(_ f: Double, over seconds: Double) -> Double {
        max(1, (f * seconds).rounded()) / seconds
    }

    @inline(__always) static func midi(_ m: Double) -> Double { 440 * pow(2, (m - 69) / 12) }

    // MARK: - Lo-fi

    private struct Chord { let bass: Int; let a: [Int]; let b: [Int] }

    static func lofi() -> StereoLoop {
        let bpm = 76.0
        let beat = 60 / bpm
        let bars = 16
        let seconds = beat * 4 * Double(bars)
        let n = Int(seconds * sr)
        var rng = DRNG(0x10F1)

        // F major: Gm9 – C13 – Fmaj9 – Dm9 (ii–V–I–vi), turnaround A7(b9) on the last bar.
        let gm9 = Chord(bass: 43, a: [58, 62, 65, 69], b: [62, 65, 69, 70])
        let c13 = Chord(bass: 36, a: [58, 64, 69, 74], b: [64, 69, 70, 74])
        let fmaj9 = Chord(bass: 41, a: [57, 60, 64, 67], b: [64, 67, 69, 72])
        let dm9 = Chord(bass: 38, a: [53, 57, 60, 64], b: [64, 65, 69, 72])
        let a7b9 = Chord(bass: 45, a: [55, 61, 64, 70], b: [61, 64, 67, 70])
        let prog = [gm9, c13, fmaj9, dm9]

        var keys = StereoLoop(count: n)
        var bass = [Float](repeating: 0, count: n)
        var drums = StereoLoop(count: n)

        let swing = 0.58   // off-8ths land at 0.58 of the beat
        func t(_ bar: Int, _ beatPos: Double) -> Double {
            let whole = floor(beatPos), frac = beatPos - whole
            let swung = frac == 0.5 ? swing : frac
            return (Double(bar) * 4 + whole + swung) * beat
        }

        for bar in 0..<bars {
            let cycle = bar / 4
            let chord = bar == bars - 1 ? a7b9 : prog[bar % 4]
            let voicing = (cycle % 2 == 0) ? chord.a : chord.b

            // Chord rhythm varies per cycle.
            let hits: [(Double, Double)]   // (beat, duration in beats)
            switch (cycle + bar) % 3 {
            case 0: hits = [(0, 3.7)]
            case 1: hits = [(0, 1.4), (2.5, 1.4)]
            default: hits = [(0, 2.3), (3.5, 0.6)]
            }
            for (hb, hd) in hits {
                let vel = Float(rng.range(0.55, 0.75)) * (hb == 0 ? 1 : 0.8)
                for (k, m) in voicing.enumerated() {
                    let strum = Double(k) * rng.range(0.012, 0.022)
                    rhodes(&keys, at: t(bar, hb) + strum, dur: hd * beat, midi: Double(m), vel: vel,
                           pan: Float(k) / Float(voicing.count - 1) * 0.5 - 0.25, n: n)
                }
            }

            // Sparse melody noodle on alternating bars (F major pentatonic, upper register).
            if bar % 2 == 1 && rng.chance(0.75) {
                let scale = [72, 74, 76, 79, 81, 84]
                var pos = [0.5, 1.0, 1.5, 2.0, 2.5][Int(rng.uni() * 3)]
                let count = 2 + Int(rng.uni() * 3)
                var idx = Int(rng.uni() * Double(scale.count))
                for _ in 0..<count where pos < 3.75 {
                    rhodes(&keys, at: t(bar, pos), dur: 0.9 * beat, midi: Double(scale[idx]),
                           vel: Float(rng.range(0.32, 0.45)), pan: 0.2, n: n)
                    idx = max(0, min(scale.count - 1, idx + [-2, -1, 1, 2][Int(rng.uni() * 4)]))
                    pos += [0.5, 1.0][Int(rng.uni() * 2)]
                }
            }

            // Bass: root, fifth/octave, occasional approach note into the next bar.
            let root = Double(chord.bass)
            bassNote(&bass, at: t(bar, 0), dur: 1.7 * beat, midi: root, vel: 0.9, n: n)
            bassNote(&bass, at: t(bar, 2.5), dur: 0.9 * beat, midi: root + (rng.chance(0.5) ? 7 : 12), vel: 0.6, n: n)
            if rng.chance(0.45) {
                let next = Double((bar == bars - 1 ? gm9 : (bar == bars - 2 ? a7b9 : prog[(bar + 1) % 4])).bass)
                bassNote(&bass, at: t(bar, 3.5), dur: 0.45 * beat, midi: next + (rng.chance(0.5) ? 1 : -1), vel: 0.5, n: n)
            }

            // Drums: muffled boom-bap.
            kick(&drums, at: t(bar, 0), vel: 1.0, n: n)
            kick(&drums, at: t(bar, 2.5), vel: 0.75, n: n)
            if rng.chance(0.3) { kick(&drums, at: t(bar, 1.75), vel: 0.45, n: n) }
            rim(&drums, at: t(bar, 1) + 0.012, vel: 0.85, rng: &rng, n: n)
            rim(&drums, at: t(bar, 3) + 0.012, vel: 0.85, rng: &rng, n: n)
            for e in 0..<8 {
                let pos = Double(e) * 0.5
                if rng.chance(0.12) { continue }
                let accent: Float = e % 2 == 0 ? 0.55 : 0.32
                hat(&drums, at: t(bar, pos), vel: accent * Float(rng.range(0.8, 1.1)), rng: &rng, n: n)
            }
            if bar % 8 == 7 {   // small fill
                rim(&drums, at: t(bar, 3.5), vel: 0.4, rng: &rng, n: n)
                rim(&drums, at: t(bar, 3.75), vel: 0.3, rng: &rng, n: n)
            }
        }

        // Keys: slow tremolo (whole cycles over the loop), stereo.
        let trem = periodic(2.8, over: seconds)
        for i in 0..<n {
            let ph = 2 * Double.pi * trem * Double(i) / sr
            keys.l[i] *= Float(0.88 + 0.12 * sin(ph))
            keys.r[i] *= Float(0.88 + 0.12 * sin(ph + 1.2))
        }

        // Bass bus: low-pass.
        var bassLP = Biquad(.lowpass, 380, q: 0.6)
        looped(&bass) { bassLP.process($0) }

        // Drum bus: soft and muffled.
        var dl = Biquad(.lowpass, 4200, q: 0.6), dr = Biquad(.lowpass, 4200, q: 0.6)
        looped(&drums.l) { dl.process($0) }
        looped(&drums.r) { dr.process($0) }

        var mix = StereoLoop(count: n)
        for i in 0..<n {
            mix.l[i] = keys.l[i] * 0.9 + bass[i] * 0.85 + drums.l[i] * 0.42
            mix.r[i] = keys.r[i] * 0.9 + bass[i] * 0.85 + drums.r[i] * 0.42
        }

        // Tape wow & flutter (modulated delay; whole LFO cycles over the loop).
        let wow = periodic(0.45, over: seconds), flutter = periodic(5.7, over: seconds)
        func tape(_ x: inout [Float], phase: Double) {
            var line = [Float](repeating: 0, count: 4096)
            var w = 0
            var i = 0
            let n2 = x.count
            looped(&x) { s in
                line[w] = s
                let n = Double(i % n2)
                let d = 0.006 * sr + 0.0018 * sr * sin(2 * .pi * wow * n / sr + phase)
                    + 0.00012 * sr * sin(2 * .pi * flutter * n / sr)
                var rp = Double(w) - d
                if rp < 0 { rp += 4096 }
                let i0 = Int(rp) % 4096, i1 = (i0 + 1) % 4096
                let f = Float(rp - floor(rp))
                let y = line[i0] * (1 - f) + line[i1] * f
                w = (w + 1) % 4096
                i += 1
                return y
            }
        }
        tape(&mix.l, phase: 0)
        tape(&mix.r, phase: 0.3)

        // Room.
        var rvl = Reverb(spread: 0), rvr = Reverb(spread: 23)
        var wetL = mix.l, wetR = mix.r
        looped(&wetL) { rvl.process($0) }
        looped(&wetR) { rvr.process($0) }
        for i in 0..<n {
            mix.l[i] = mix.l[i] * 0.85 + wetL[i] * 0.28
            mix.r[i] = mix.r[i] * 0.85 + wetR[i] * 0.28
        }

        // Vinyl: hiss + crackle (added after the room so it sits "on top").
        var hissL = Biquad(.highpass, 1800), hissR = Biquad(.highpass, 1800)
        for i in 0..<n {
            mix.l[i] += hissL.process(rng.bi()) * 0.006
            mix.r[i] += hissR.process(rng.bi()) * 0.006
        }
        var crackle = 0
        while crackle < n {
            crackle += Int(rng.range(0.03, 0.35) * sr)
            let amp = Float(rng.range(0.02, 0.09)) * (rng.chance(0.08) ? 2 : 1)
            let len = 6 + Int(rng.uni() * 30)
            let side = rng.uni()
            var hp = Biquad(.highpass, 2500)
            for k in 0..<len {
                let idx = (crackle + k) % n
                let v = hp.process(rng.bi() * amp * Float(1 - Double(k) / Double(len)))
                mix.l[idx] += v * Float(side < 0.5 ? 1 : 0.5)
                mix.r[idx] += v * Float(side >= 0.5 ? 1 : 0.5)
            }
        }

        // Master tone: gentle low-pass + rumble cut.
        var ml = Biquad(.lowpass, 7000, q: 0.6), mr = Biquad(.lowpass, 7000, q: 0.6)
        var hl = Biquad(.highpass, 32), hr = Biquad(.highpass, 32)
        looped(&mix.l) { hl.process(ml.process($0)) }
        looped(&mix.r) { hr.process(mr.process($0)) }

        finish(&mix, rms: targetRMS(.lofi))
        return mix
    }

    /// Electric-piano-like voice (FM tine + body), written with wrap-around so tails cross the loop seam.
    private static func rhodes(_ b: inout StereoLoop, at t0: Double, dur: Double, midi m: Double, vel: Float,
                               pan: Float, n: Int) {
        let f = midi(m)
        let release = 0.18
        let decay = 2.6 - (m - 50) * 0.03
        let total = dur + release
        let start = Int(t0 * sr)
        let len = Int(total * sr)
        let gl = sqrtf(0.5 - pan * 0.5) * vel * 0.16, gr = sqrtf(0.5 + pan * 0.5) * vel * 0.16
        let w = 2 * Double.pi * f / sr
        let brightness = 0.6 + Double(vel) * 0.9
        b.l.withUnsafeMutableBufferPointer { L in
            b.r.withUnsafeMutableBufferPointer { R in
                for i in 0..<len {
                    let tt = Double(i) / sr
                    var env = tt < 0.006 ? tt / 0.006 : exp(-(tt - 0.006) / decay)
                    if tt > dur { env *= max(0, 1 - (tt - dur) / release) }
                    let index = brightness * (1.1 * exp(-tt / 0.22) + 0.18)
                    let ph = w * Double(i)
                    var y = sin(ph + index * sin(ph))
                    y += 0.10 * sin(2 * ph)
                    y += 0.12 * exp(-tt / 0.04) * sin(7 * ph)
                    let v = Float(y * env)
                    let idx = (start + i) % n
                    L[idx] += v * gl
                    R[idx] += v * gr
                }
            }
        }
    }

    private static func bassNote(_ b: inout [Float], at t0: Double, dur: Double, midi m: Double, vel: Float, n: Int) {
        let f = midi(m)
        let start = Int(t0 * sr), len = Int((dur + 0.08) * sr)
        let w = 2 * Double.pi * f / sr
        b.withUnsafeMutableBufferPointer { B in
            for i in 0..<len {
                let tt = Double(i) / sr
                var env = tt < 0.012 ? tt / 0.012 : exp(-(tt - 0.012) / 1.1)
                if tt > dur { env *= max(0, 1 - (tt - dur) / 0.08) }
                let ph = w * Double(i)
                let y = sin(ph) + 0.25 * sin(2 * ph) + 0.06 * sin(3 * ph)
                B[(start + i) % n] += Float(y * env) * vel * 0.24
            }
        }
    }

    private static func kick(_ b: inout StereoLoop, at t0: Double, vel: Float, n: Int) {
        let start = Int(t0 * sr), len = Int(0.35 * sr)
        var phase = 0.0
        for i in 0..<len {
            let tt = Double(i) / sr
            let f = 50 + 65 * exp(-tt / 0.028)
            phase += 2 * .pi * f / sr
            let env = (tt < 0.003 ? tt / 0.003 : 1) * exp(-tt / 0.16)
            let v = Float(sin(phase) * env) * vel * 0.5
            let idx = (start + i) % n
            b.l[idx] += v; b.r[idx] += v
        }
    }

    private static func rim(_ b: inout StereoLoop, at t0: Double, vel: Float, rng: inout DRNG, n: Int) {
        let start = Int(t0 * sr), len = Int(0.18 * sr)
        var bp = Biquad(.bandpass, 1900, q: 1.1)
        var lp = Biquad(.lowpass, 3500)
        for i in 0..<len {
            let tt = Double(i) / sr
            let noise = bp.process(rng.bi()) * Float(exp(-tt / 0.055))
            let body = Float(sin(2 * .pi * 330 * tt) * exp(-tt / 0.018)) * 0.5
            let v = lp.process(noise * 1.4 + body) * vel * 0.32
            let idx = (start + i) % n
            b.l[idx] += v * 0.9; b.r[idx] += v
        }
    }

    private static func hat(_ b: inout StereoLoop, at t0: Double, vel: Float, rng: inout DRNG, n: Int) {
        let start = Int(t0 * sr), len = Int(0.07 * sr)
        var hp = Biquad(.highpass, 6500, q: 0.8)
        for i in 0..<len {
            let tt = Double(i) / sr
            let v = hp.process(rng.bi()) * Float(exp(-tt / 0.022)) * vel * 0.16
            let idx = (start + i) % n
            b.l[idx] += v * 0.7; b.r[idx] += v
        }
    }

    // MARK: - Rain

    static func rain() -> StereoLoop {
        let seconds = 40.0, fade = 3.0
        let n = Int(seconds * sr), x = Int(fade * sr), total = n + x
        var rng = DRNG(0xA11)
        var b = StereoLoop(count: total)

        // Steady bed: band-limited noise with slow swells, independent per channel.
        var hl = Biquad(.highpass, 350), hr = Biquad(.highpass, 350)
        var ll = Biquad(.lowpass, 5200), lr = Biquad(.lowpass, 5200)
        var ml = Biquad(.bandpass, 1100, q: 0.6), mr = Biquad(.bandpass, 1300, q: 0.6)
        let p1 = rng.range(0, 6), p2 = rng.range(0, 6)
        for i in 0..<total {
            let tt = Double(i) / sr
            let swell = Float(0.78 + 0.14 * sin(2 * .pi * tt / 17 + p1) + 0.08 * sin(2 * .pi * tt / 7.3 + p2))
            b.l[i] = (ll.process(hl.process(rng.bi())) * 0.5 + ml.process(rng.bi()) * 0.35) * swell
            b.r[i] = (lr.process(hr.process(rng.bi())) * 0.5 + mr.process(rng.bi()) * 0.35) * swell
        }

        // Distant rumble: brown noise, very low.
        var brown: Float = 0
        var rumble = Biquad(.lowpass, 140, q: 0.6)
        for i in 0..<total {
            brown = brown * 0.995 + rng.bi() * 0.05
            let tt = Double(i) / sr
            let v = rumble.process(brown) * Float(0.6 + 0.4 * sin(2 * .pi * tt / 23)) * 1.2
            b.l[i] += v; b.r[i] += v
        }

        // Droplets: resonant ticks on roofs/leaves.
        var pos = 0
        while pos < total {
            pos += Int(rng.range(0.01, 0.09) * sr)
            let f = rng.range(1800, 5200)
            var bp = Biquad(.bandpass, f, q: rng.range(4, 10))
            let amp = Float(rng.range(0.15, 0.6))
            let decay = rng.range(0.008, 0.03)
            let pan = Float(rng.uni())
            let len = Int(decay * 5 * sr)
            for k in 0..<len {
                let idx = pos + k
                if idx >= total { break }
                let exc: Float = k < 3 ? rng.bi() * 4 : 0
                let v = bp.process(exc) * amp * Float(exp(-Double(k) / sr / decay))
                b.l[idx] += v * (1 - pan); b.r[idx] += v * pan
            }
        }

        var out = crossfadeLoop(b, n: n, x: x)
        finish(&out, rms: targetRMS(.rain))
        return out
    }

    // MARK: - Night pond

    static func pond() -> StereoLoop {
        let seconds = 48.0, fade = 3.0
        let n = Int(seconds * sr), x = Int(fade * sr), total = n + x
        var rng = DRNG(0x90D)
        var b = StereoLoop(count: total)

        // Water lapping: low-passed brown-ish noise, amplitude rocked by slow waves.
        var bl: Float = 0, br: Float = 0
        var wl = Biquad(.lowpass, 520, q: 0.7), wr = Biquad(.lowpass, 560, q: 0.7)
        let ph = (0..<6).map { _ in rng.range(0, 6.28) }
        for i in 0..<total {
            let tt = Double(i) / sr
            bl = bl * 0.97 + rng.bi() * 0.2
            br = br * 0.97 + rng.bi() * 0.2
            func lap(_ a: Double, _ b: Double, _ c: Double) -> Float {
                let s = 0.5 * sin(2 * .pi * 0.17 * tt + a) + 0.35 * sin(2 * .pi * 0.29 * tt + b) + 0.25 * sin(2 * .pi * 0.43 * tt + c)
                return Float(0.4 + 0.6 * pow(max(0, s), 1.5))
            }
            b.l[i] = wl.process(bl) * lap(ph[0], ph[1], ph[2]) * 0.9
            b.r[i] = wr.process(br) * lap(ph[3], ph[4], ph[5]) * 0.9
        }

        // Occasional plips.
        var pos = 0
        while pos < total {
            pos += Int(rng.range(1.5, 4.5) * sr)
            var bp = Biquad(.bandpass, rng.range(700, 1500), q: 9)
            let pan = Float(rng.uni()), amp = Float(rng.range(0.05, 0.12))
            for k in 0..<Int(0.12 * sr) {
                let idx = pos + k
                if idx >= total { break }
                let exc: Float = k < 4 ? rng.bi() * 3 : 0
                let v = bp.process(exc) * amp * Float(exp(-Double(k) / sr / 0.03))
                b.l[idx] += v * (1 - pan); b.r[idx] += v * pan
            }
        }

        // Crickets: short pulse trains on a high carrier, each with its own rhythm and pauses.
        for c in 0..<3 {
            let carrier = [4300.0, 4750.0, 5200.0][c]
            let pan = Float([0.2, 0.75, 0.5][c])
            let amp = Float([0.05, 0.04, 0.032][c])
            var tpos = rng.range(0, 1.5)
            while tpos < Double(total) / sr {
                let pulses = 3 + Int(rng.uni() * 2)
                for p in 0..<pulses {
                    let s0 = Int((tpos + Double(p) * 0.032) * sr)
                    let len = Int(0.018 * sr)
                    for k in 0..<len {
                        let idx = s0 + k
                        if idx >= total { break }
                        let e = sin(Double.pi * Double(k) / Double(len))
                        let v = Float(sin(2 * .pi * carrier * Double(k) / sr) * e * e) * amp
                        b.l[idx] += v * (1 - pan); b.r[idx] += v * pan
                    }
                }
                tpos += rng.range(0.8, 1.3)
                if rng.chance(0.06) { tpos += rng.range(3, 7) }   // rests
            }
        }

        // Frogs: rare, soft low croaks.
        var ft = rng.range(2, 6)
        while ft < Double(total) / sr {
            let croaks = 2 + Int(rng.uni() * 2)
            let pan = Float(rng.range(0.15, 0.85))
            let f0 = rng.range(150, 210)
            for cIdx in 0..<croaks {
                let s0 = Int((ft + Double(cIdx) * 0.22) * sr)
                let len = Int(0.13 * sr)
                var f1 = Biquad(.bandpass, 620, q: 3), f2 = Biquad(.bandpass, 1250, q: 4)
                var phase = 0.0
                for k in 0..<len {
                    let idx = s0 + k
                    if idx >= total { break }
                    let tt = Double(k) / Double(len)
                    phase += f0 * (1 + 0.15 * (1 - tt)) / sr
                    let saw = Float(2 * (phase - floor(phase)) - 1)
                    let env = Float(sin(Double.pi * tt))
                    let v = (f1.process(saw) * 0.8 + f2.process(saw) * 0.4) * env * 0.045
                    b.l[idx] += v * (1 - pan); b.r[idx] += v * pan
                }
            }
            ft += rng.range(7, 16)
        }

        // Gentle wind: sweeping band-pass noise, very low.
        var wbl = Biquad(.bandpass, 450, q: 0.8), wbr = Biquad(.bandpass, 450, q: 0.8)
        for i in 0..<total {
            if i % 256 == 0 {
                let tt = Double(i) / sr
                let fc = 420 + 220 * sin(2 * .pi * tt / 19)
                wbl.set(.bandpass, fc, q: 0.8); wbr.set(.bandpass, fc * 1.08, q: 0.8)
            }
            let tt = Double(i) / sr
            let a = Float(0.25 + 0.75 * pow(max(0, sin(2 * .pi * tt / 26)), 3)) * 0.12
            b.l[i] += wbl.process(rng.bi()) * a
            b.r[i] += wbr.process(rng.bi()) * a
        }

        // A little air.
        var rvl = Reverb(spread: 0, room: 0.78, damp: 0.5), rvr = Reverb(spread: 23, room: 0.78, damp: 0.5)
        for i in 0..<total {
            b.l[i] += rvl.process(b.l[i]) * 0.18
            b.r[i] += rvr.process(b.r[i]) * 0.18
        }

        var out = crossfadeLoop(b, n: n, x: x)
        finish(&out, rms: targetRMS(.pond))
        return out
    }
}
