import AVFoundation

// CONTRACT (owned by the AUDIO+UI agent; Notch + Scene call it). Keep signatures.

enum CharacterMoment {
    case bigCatch      // Big Catch celebration (signature SFX + voice line)
    case fidget        // occasional idle action on the strip (quiet; rate-limited)
    case equip         // skin equipped in Wardrobe
    case luckyClaim    // user clicked a Lucky Bite
}

/// Character sounds: bundled SFX + voice lines (Resources/Audio/{sfx,voice}).
/// Files are decoded once (lazily) into mono 44.1k buffers, loudness-matched, and played through
/// AudioHub's SFX mixer — so sfxVolume / soundOn apply and the engine's idle-pausing keeps working.
/// Voice lines are discovered at runtime: any Audio/voice/<skinID>*.{mp3,m4a,wav,caf,aiff} is used.
final class CharacterAudio {
    static let shared = CharacterAudio()

    /// One scheduled sound in a sequence.
    struct Cue: Equatable {
        enum Source: Equatable { case sfx(String), voice(URL) }
        let source: Source
        let delay: Double          // seconds after the sequence starts
        let gain: Float            // relative gain after loudness matching (1 = reference loudness)
        var rate: Float = 1        // playback rate (pitch-shifts; used for quick reactions)
        var maxDuration: Double? = nil  // trim (with short fade-out)
        var duckable = false       // lowered while a voice line plays
    }

    // MARK: Mapping (pure; also used by the offline test harness)

    /// Signature SFX for the Big Catch moment, in order (~0.45s apart).
    static func signature(_ skin: String) -> [String] {
        switch skin {
        case "fan_doraemon": return ["doraemon_gadget", "doraemon_bell"]
        case "fan_chaien": return ["chaien_mic"]
        case "fan_nobita": return ["nobita_fail"]
        case "fan_suneo": return ["suneo_flex"]
        case "fan_tungtung": return ["tungtung_knock"]
        case "fan_tralalero": return ["tralalero_chomp"]
        case "fan_ballerina": return ["ballerina_spin"]
        case "fan_bombardiro": return ["bombardiro_flyby"]
        case "fan_patapim": return ["patapim_steps"]
        default: return []
        }
    }

    /// Quiet idle-action sound (fidgets). Only the ones that read as an "action".
    static func fidgetSFX(_ skin: String) -> String? {
        switch skin {
        case "fan_doraemon": return "doraemon_munch"
        case "fan_tungtung": return "tungtung_knock"
        case "fan_ballerina": return "ballerina_spin"
        case "fan_patapim": return "patapim_steps"
        case "fan_tralalero": return "tralalero_chomp"
        default: return nil
        }
    }

    static func voiceLines(_ skin: String) -> [URL] { Assets.audio("voice", prefix: skin) }

    static func plan(_ moment: CharacterMoment, skin: String, voice: URL?, includeFidgetSFX: Bool = true) -> [Cue] {
        switch moment {
        case .bigCatch:
            // Fanfare is a quiet bed; the signature sound is the star; the voice lands on top.
            var cues = [Cue(source: .sfx("bigcatch_fanfare"), delay: 0, gain: 0.5, duckable: true)]
            let sig = signature(skin)
            for (i, s) in sig.enumerated() {
                cues.append(Cue(source: .sfx(s), delay: 0.15 + Double(i) * 0.45, gain: 0.95))
            }
            if let v = voice {
                cues.append(Cue(source: .voice(v), delay: sig.isEmpty ? 0.4 : 0.55, gain: 1.1))
            }
            return cues
        case .fidget:
            var cues: [Cue] = []
            if includeFidgetSFX, let s = fidgetSFX(skin) { cues.append(Cue(source: .sfx(s), delay: 0, gain: 0.4)) }
            if let v = voice { cues.append(Cue(source: .voice(v), delay: cues.isEmpty ? 0 : 0.3, gain: 0.7)) }
            return cues
        case .equip:
            if let v = voice { return [Cue(source: .voice(v), delay: 0, gain: 1.0)] }
            return signature(skin).prefix(1).map { Cue(source: .sfx($0), delay: 0, gain: 0.85) }
        case .luckyClaim:
            var cues = [Cue(source: .sfx("lucky_rim"), delay: 0, gain: 0.75)]
            if let v = voice { cues.append(Cue(source: .voice(v), delay: 0.25, gain: 1.0)) }
            return cues
        }
    }

    static func planEvent(_ e: WorldEvent, tapped: Bool?) -> [Cue] {
        let base: String
        switch e {
        case .shootingStar: base = "event_shootingstar"
        case .catThief: base = "event_catthief"
        case .seagull: base = "event_seagull"
        case .goldenHour: base = "event_goldenhour"
        }
        guard let tapped else {
            // Arrival: soft — these interrupt nothing, they just announce.
            return [Cue(source: .sfx(base), delay: 0, gain: e == .goldenHour ? 0.4 : 0.6)]
        }
        if tapped {
            // Short, higher-pitched reaction (trimmed reuse of the event sound).
            switch e {
            case .shootingStar:
                return [Cue(source: .sfx("lucky_rim"), delay: 0, gain: 0.75, rate: 1.25, maxDuration: 0.9)]
            case .catThief:
                return [Cue(source: .sfx("event_catthief"), delay: 0, gain: 0.7, rate: 1.5, maxDuration: 0.45)]
            case .seagull:
                return [Cue(source: .sfx("event_seagull"), delay: 0, gain: 0.7, rate: 1.35, maxDuration: 0.5)]
            case .goldenHour:
                return []
            }
        }
        // Untapped end: only the cat leaves a (smug, lower) sound — it got away with some gold.
        return e == .catThief ? [Cue(source: .sfx("event_catthief"), delay: 0, gain: 0.45, rate: 0.85, maxDuration: 0.6)] : []
    }

    // MARK: Rate limits & voice choice

    private var lastFidgetSFX = Date.distantPast
    private var lastFidgetVoice = Date.distantPast
    private var lastVoice: [String: URL] = [:]

    private func pickVoice(_ skin: String) -> URL? {
        let lines = CharacterAudio.voiceLines(skin)
        guard var pick = lines.randomElement() else { return nil }
        if lines.count > 1 { while pick == lastVoice[skin] { pick = lines.randomElement()! } }
        lastVoice[skin] = pick
        return pick
    }

    // MARK: Public API

    /// Play the skin's sound for a moment (signature SFX and/or a random voice line). Respects sound settings.
    func play(_ moment: CharacterMoment, skin: String) {
        guard Thread.isMainThread else { DispatchQueue.main.async { self.play(moment, skin: skin) }; return }
        guard AppSettings.shared.soundOn else { return }
        var voice: URL?
        var fidgetSFX = true
        switch moment {
        case .bigCatch, .equip:
            voice = pickVoice(skin)
        case .luckyClaim:
            voice = Double.random(in: 0..<1) < 0.4 ? pickVoice(skin) : nil
        case .fidget:
            let now = Date()
            fidgetSFX = now.timeIntervalSince(lastFidgetSFX) > 120 && Double.random(in: 0..<1) < 0.25
            if fidgetSFX { lastFidgetSFX = now }
            if now.timeIntervalSince(lastFidgetVoice) > 300, Double.random(in: 0..<1) < 0.2, let v = pickVoice(skin) {
                voice = v
                lastFidgetVoice = now
            }
            if !fidgetSFX && voice == nil { return }
        }
        run(CharacterAudio.plan(moment, skin: skin, voice: voice, includeFidgetSFX: fidgetSFX))
    }

    /// World-event sounds: on start (tapped == nil) and on end (tapped true/false).
    func playEvent(_ e: WorldEvent, tapped: Bool?) {
        guard Thread.isMainThread else { DispatchQueue.main.async { self.playEvent(e, tapped: tapped) }; return }
        guard AppSettings.shared.soundOn else { return }
        run(CharacterAudio.planEvent(e, tapped: tapped))
    }

    // MARK: Playback

    private let hub = AudioHub.shared
    private var players: [AVAudioPlayerNode] = []
    private var varispeeds: [AVAudioUnitVarispeed] = []
    private var nextPlayer = 0
    private var cache: [String: AVAudioPCMBuffer] = [:]
    private var pending: [DispatchWorkItem] = []

    private init() {
        _ = Sound.shared   // wires sfxMixer volume to AppSettings.sfxVolume
        for _ in 0..<5 {
            let p = AVAudioPlayerNode()
            let vs = AVAudioUnitVarispeed()
            hub.engine.attach(p)
            hub.engine.attach(vs)
            hub.engine.connect(p, to: vs, format: hub.monoFormat)
            hub.engine.connect(vs, to: hub.sfxMixer, format: hub.monoFormat)
            players.append(p)
            varispeeds.append(vs)
        }
        hub.onConfigurationChange { [weak self] in self?.players.forEach { $0.stop() } }
    }

    private func run(_ cues: [Cue]) {
        guard !cues.isEmpty else { return }
        // A new sequence cancels the not-yet-started cues of the previous one (no pile-ups).
        pending.forEach { $0.cancel() }
        pending = []
        var beds: [AVAudioPlayerNode] = []
        for cue in cues {
            let w = DispatchWorkItem { [weak self] in
                guard let self, let (p, dur) = self.start(cue) else { return }
                if cue.duckable { beds.append(p) }
                if case .voice = cue.source, !beds.isEmpty {
                    let ducked = beds
                    for b in ducked { self.ramp(b, to: b.volume * 0.35, over: 0.12) }
                    DispatchQueue.main.asyncAfter(deadline: .now() + dur) {
                        for b in ducked { self.ramp(b, to: cues.first { $0.duckable }?.gain ?? 0.5, over: 0.3) }
                    }
                }
            }
            pending.append(w)
            if cue.delay <= 0 { w.perform() } else { DispatchQueue.main.asyncAfter(deadline: .now() + cue.delay, execute: w) }
        }
    }

    /// Starts a cue on the next player in the pool; returns the player and the sound's duration.
    private func start(_ cue: Cue) -> (AVAudioPlayerNode, Double)? {
        guard AppSettings.shared.soundOn, let url = CharacterAudio.url(for: cue.source),
              let buf = buffer(url, maxDuration: cue.maxDuration), hub.ensureRunning() else { return nil }
        let i = nextPlayer
        nextPlayer = (nextPlayer + 1) % players.count
        let p = players[i]
        p.stop()
        varispeeds[i].rate = cue.rate
        p.volume = cue.gain
        p.scheduleBuffer(buf, at: nil, options: [], completionHandler: nil)
        p.play()
        hub.scheduleIdle()
        return (p, Double(buf.frameLength) / AudioHub.sampleRate / Double(cue.rate))
    }

    private func ramp(_ p: AVAudioPlayerNode, to target: Float, over seconds: Double) {
        let from = p.volume, steps = 6
        for s in 1...steps {
            DispatchQueue.main.asyncAfter(deadline: .now() + seconds * Double(s) / Double(steps)) {
                p.volume = from + (target - from) * Float(s) / Float(steps)
            }
        }
    }

    static func url(for source: Cue.Source) -> URL? {
        switch source {
        case .voice(let u): return u
        case .sfx(let name):
            return Assets.audio("sfx", prefix: name).first { $0.deletingPathExtension().lastPathComponent == name }
        }
    }

    private func buffer(_ url: URL, maxDuration: Double?) -> AVAudioPCMBuffer? {
        let key = url.path + "|\(maxDuration ?? 0)"
        if let b = cache[key] { return b }
        guard let b = CharacterAudio.load(url, format: hub.monoFormat, maxDuration: maxDuration) else { return nil }
        cache[key] = b
        return b
    }

    // MARK: Decoding & loudness matching

    /// Every file is matched to this RMS (loudest 400ms window), with a peak ceiling.
    static let targetRMS: Float = 0.14
    static let peakCeiling: Float = 0.708   // -3 dBFS, same headroom as Sound's synthesized SFX

    /// Decode → mono float at `format`'s rate, trim silence, optional max duration, fades, loudness-match.
    static func load(_ url: URL, format: AVAudioFormat, maxDuration: Double? = nil) -> AVAudioPCMBuffer? {
        guard let file = try? AVAudioFile(forReading: url) else { return nil }
        let inFmt = file.processingFormat
        guard file.length > 0,
              let inBuf = AVAudioPCMBuffer(pcmFormat: inFmt, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: inBuf)) != nil,
              let conv = AVAudioConverter(from: inFmt, to: format) else { return nil }
        let cap = AVAudioFrameCount(Double(inBuf.frameLength) * format.sampleRate / inFmt.sampleRate + 4096)
        guard let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: cap) else { return nil }
        var fed = false
        var err: NSError?
        _ = conv.convert(to: out, error: &err) { _, status in
            if fed { status.pointee = .endOfStream; return nil }
            fed = true
            status.pointee = .haveData
            return inBuf
        }
        guard err == nil, out.frameLength > 0, let ch = out.floatChannelData?[0] else { return nil }
        let total = Int(out.frameLength)

        // Trim leading/trailing near-silence so sequences stay tight.
        let thr: Float = 0.003
        var start = 0
        while start < total && abs(ch[start]) < thr { start += 1 }
        var end = total
        while end > start && abs(ch[end - 1]) < thr { end -= 1 }
        if let maxD = maxDuration { end = min(end, start + Int(maxD * format.sampleRate)) }
        let n = end - start
        guard n > 0, let res = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(n)),
              let dst = res.floatChannelData?[0] else { return nil }
        res.frameLength = AVAudioFrameCount(n)
        for i in 0..<n { dst[i] = ch[start + i] }
        let fadeIn = min(n, Int(0.004 * format.sampleRate)), fadeOut = min(n, Int(0.025 * format.sampleRate))
        for i in 0..<fadeIn { dst[i] *= Float(i) / Float(fadeIn) }
        for i in 0..<fadeOut { dst[n - 1 - i] *= Float(i) / Float(fadeOut) }

        let g = matchGain(dst, n, sampleRate: format.sampleRate)
        for i in 0..<n { dst[i] *= g }
        return res
    }

    /// Gain that brings the loudest 400ms window to targetRMS, capped so the peak stays ≤ peakCeiling.
    static func matchGain(_ x: UnsafeMutablePointer<Float>, _ n: Int, sampleRate: Double) -> Float {
        let win = max(1, min(n, Int(0.4 * sampleRate)))
        var sum: Float = 0
        for i in 0..<win { sum += x[i] * x[i] }
        var best = sum
        if n > win {
            for i in win..<n {
                sum += x[i] * x[i] - x[i - win] * x[i - win]
                best = max(best, sum)
            }
        }
        let rms = sqrt(max(best, 0) / Float(win))
        var peak: Float = 0
        for i in 0..<n { peak = max(peak, abs(x[i])) }
        guard rms > 1e-5, peak > 1e-5 else { return 1 }
        return min(targetRMS / rms, peakCeiling / peak)
    }
}
