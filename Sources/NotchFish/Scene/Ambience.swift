import AVFoundation
import Combine

/// Background music (lo-fi / rain / night pond), all procedurally generated.
/// Decides on its own whether to play: soundOn && musicPlaying && style != .off.
/// Reacts live to settings with smooth fades, and publishes timing to `MusicSync` for visuals.
final class Ambience {
    static let shared = Ambience()

    static let fadeDuration = 1.8
    static let previewDuration = 6.0

    private let hub = AudioHub.shared
    private let players = [AVAudioPlayerNode(), AVAudioPlayerNode()]
    private var gains: [Float] = [0, 0]
    private var targets: [Float] = [0, 0]
    private var playerStyle: [AmbienceStyle?] = [nil, nil]
    private var current: Int?               // index of the player that carries `wanted`
    private var wanted: AmbienceStyle?      // what should be audible right now
    private var cache: [AmbienceStyle: AVAudioPCMBuffer] = [:]
    private var energyCurves: [AmbienceStyle: [Float]] = [:]
    private var syncTimer: Timer?
    private var generating: Set<AmbienceStyle> = []
    private let genQueue = DispatchQueue(label: "notchfish.ambience.gen", qos: .utility)

    private var enabled = true
    private var previewStyle: AmbienceStyle?
    private var previewWork: DispatchWorkItem?
    private var fadeTimer: Timer?
    private var cancellables: Set<AnyCancellable> = []

    /// True while a soundscape is audible (or fading).
    var isPlaying: Bool { players.indices.contains { players[$0].isPlaying && (gains[$0] > 0 || targets[$0] > 0) } }

    private var settings: AppSettings { AppSettings.shared }

    private init() {
        for p in players {
            hub.engine.attach(p)
            hub.engine.connect(p, to: hub.ambienceMixer, format: hub.stereoFormat)
            p.volume = 0
        }
        applyVolume(settings.ambienceVolume)
        hub.keepAlive = { [weak self] in self?.isPlaying ?? false }

        settings.$ambienceVolume.sink { [weak self] v in self?.applyVolume(v) }.store(in: &cancellables)
        // @Published fires before the stored value changes: re-evaluate on the next runloop turn.
        let s = settings
        Publishers.MergeMany(
            s.$ambienceStyle.map { _ in () }.eraseToAnyPublisher(),
            s.$musicPlaying.map { _ in () }.eraseToAnyPublisher(),
            s.$soundOn.map { _ in () }.eraseToAnyPublisher()
        )
        .receive(on: DispatchQueue.main)
        .sink { [weak self] in self?.refresh() }
        .store(in: &cancellables)

        MusicSync.shared.position = { [weak self] in self?.musicPosition() ?? 0 }

        hub.onConfigurationChange { [weak self] in self?.recoverFromConfigChange() }
        DispatchQueue.main.async { [weak self] in self?.refresh() }
    }

    // MARK: Public API

    func start() { enabled = true; refresh() }

    func stop() {
        enabled = false
        previewStyle = nil
        previewWork?.cancel()
        refresh()
    }

    /// Play/pause the music (persists in settings; the Combine observer refreshes playback).
    func togglePlay() {
        settings.musicPlaying.toggle()
    }

    /// Audition a style for a few seconds, then fall back to whatever should be playing.
    func preview(_ style: AmbienceStyle) {
        guard style.isSynth else { return }
        previewStyle = style
        previewWork?.cancel()
        refresh()
        // If it's already buffered, the timer starts now; otherwise when playback starts.
        if cache[style] != nil { schedulePreviewEnd() }
    }

    /// Re-evaluate whether (and what) to play.
    func refresh() {
        guard Thread.isMainThread else { DispatchQueue.main.async { self.refresh() }; return }
        let music = MusicPlayer.shared
        let shouldPlay = enabled && settings.soundOn && settings.musicPlaying && settings.ambienceStyle != .off
            && !music.otherAppPlaying   // Spotify / Apple Music is playing: stay quiet
        let desired: AmbienceStyle? = settings.soundOn ? (previewStyle ?? (shouldPlay ? settings.ambienceStyle : nil)) : nil
        if let d = desired, d.isPlaylist {
            playlistStyle = d
            transition(to: nil)
            music.play(d)
        } else {
            playlistStyle = nil
            if settings.ambienceStyle.isPlaylist { music.pause() } else { music.stop() }
            transition(to: desired)
        }
        updateSync()
    }
    /// Set while My Music / YouTube is the audible source (played by MusicPlayer, not the engine).
    private var playlistStyle: AmbienceStyle?

    // MARK: Transitions

    private func transition(to style: AmbienceStyle?) {
        wanted = style
        // Already playing this style: make sure it's (fading) up.
        if let c = current, let st = style, playerStyle[c] == st, players[c].isPlaying {
            targets[c] = 1
            startFade()
            return
        }
        // Fade out whatever is playing.
        for i in players.indices where targets[i] > 0 { targets[i] = 0 }
        current = nil
        startFade()
        guard let st = style else { return }
        withBuffer(st) { [weak self] buf in
            guard let self, self.wanted == st else { return }
            if let c = self.current, self.playerStyle[c] == st { return }
            self.startPlayer(st, buf)
        }
    }

    private func startPlayer(_ style: AmbienceStyle, _ buf: AVAudioPCMBuffer) {
        // Prefer a player that is silent and not fading.
        let idx = players.indices.first { !players[$0].isPlaying || (gains[$0] == 0 && targets[$0] == 0) }
            ?? players.indices.min { gains[$0] < gains[$1] }!
        guard hub.ensureRunning() else { return }
        let p = players[idx]
        p.stop()
        gains[idx] = 0
        p.volume = 0
        p.scheduleBuffer(buf, at: nil, options: .loops, completionHandler: nil)
        p.play()
        posAnchor = nil
        playerStyle[idx] = style
        targets[idx] = 1
        current = idx
        startFade()
        updateSync()
        if style == previewStyle { schedulePreviewEnd() }
    }

    private func schedulePreviewEnd() {
        previewWork?.cancel()
        let w = DispatchWorkItem { [weak self] in
            self?.previewStyle = nil
            self?.refresh()
        }
        previewWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + Ambience.previewDuration, execute: w)
    }

    private func startFade() {
        guard fadeTimer == nil else { return }
        let step = Float(1.0 / 60.0 / Ambience.fadeDuration)
        let t = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] timer in
            guard let self else { timer.invalidate(); return }
            var busy = false
            for i in self.players.indices {
                let g = self.gains[i], tg = self.targets[i]
                if g == tg { continue }
                let ng = g < tg ? min(tg, g + step) : max(tg, g - step)
                self.gains[i] = ng
                self.players[i].volume = ng * ng * (3 - 2 * ng)   // smoothstep: no clicks
                if ng == tg {
                    if tg == 0 {
                        self.players[i].stop()
                        self.playerStyle[i] = nil
                    }
                } else {
                    busy = true
                }
            }
            if !busy {
                timer.invalidate()
                self.fadeTimer = nil
                // Fades settled: drop loops nobody is playing (re-rendered on demand in ~1s).
                self.trimCache(keeping: Set(self.playerStyle.compactMap { $0 }))
                self.updateSync()
                if !self.isPlaying { self.hub.scheduleIdle(after: 1) }
            }
        }
        RunLoop.main.add(t, forMode: .common)
        fadeTimer = t
    }

    // MARK: MusicSync

    /// The player whose music visuals should follow: the one fading in / holding, else the loudest.
    private var syncPlayer: Int? {
        if let c = current, players[c].isPlaying { return c }
        let live = players.indices.filter { players[$0].isPlaying && gains[$0] > 0 }
        return live.max { gains[$0] < gains[$1] }
    }

    /// Seconds into the current loop's musical timeline (beat 0 = loop start = first downbeat),
    /// compensated for output latency and interpolated between render cycles.
    /// Cheap per-frame position: re-anchors on the player clock at most once a second
    /// (`playerTime(forNodeTime:)` is expensive) and extrapolates on the host clock in between.
    private func musicPosition() -> Double {
        if playlistStyle != nil { return MusicPlayer.shared.position }
        guard let i = syncPlayer, let st = playerStyle[i], let buf = cache[st] else { posAnchor = nil; return 0 }
        let now = CACurrentMediaTime()
        let lenSec = Double(buf.frameLength) / AudioHub.sampleRate
        if let a = posAnchor, a.player == i, a.style == st, now - a.host < 1.0, lenSec > 0 {
            return (a.pos + (now - a.host)).truncatingRemainder(dividingBy: lenSec)
        }
        let p = exactMusicPosition(i, buf)
        posAnchor = (i, st, now, p)
        return p
    }
    private var posAnchor: (player: Int, style: AmbienceStyle, host: Double, pos: Double)?

    private func exactMusicPosition(_ i: Int, _ buf: AVAudioPCMBuffer) -> Double {
        let p = players[i]
        guard let nt = p.lastRenderTime, let pt = p.playerTime(forNodeTime: nt) else { return 0 }
        let len = Int64(buf.frameLength)
        guard len > 0 else { return 0 }
        var frames = Double(pt.sampleTime)
        if nt.isHostTimeValid {
            let now = AVAudioTime.seconds(forHostTime: mach_absolute_time())
            let rendered = AVAudioTime.seconds(forHostTime: nt.hostTime)
            frames += max(0, min(0.1, now - rendered)) * pt.sampleRate
        }
        let latency = hub.engine.outputNode.presentationLatency
        frames -= latency * pt.sampleRate
        var m = frames.truncatingRemainder(dividingBy: Double(len))
        if m < 0 { m += Double(len) }
        return m / pt.sampleRate
    }

    static func bpm(for style: AmbienceStyle) -> Double {
        switch style {
        case .lofi: return AmbienceSynth.lofiBPM
        case .rain: return 60
        case .pond: return 57     // ≈ average cricket chirp-train rate (one every ~1.05s)
        case .mine, .youtube: return 100   // unknown tempo: a relaxed generic pulse
        case .off: return 60
        }
    }

    /// Update MusicSync (style/bpm/energy) ~30×/s while anything is audible; idle otherwise.
    private func updateSync() {
        let sync = MusicSync.shared
        if let ps = playlistStyle {
            sync.style = ps
            sync.bpm = Ambience.bpm(for: ps)
            sync.energy = 0.5
            syncTimer?.invalidate(); syncTimer = nil
            return
        }
        guard let i = syncPlayer, let st = playerStyle[i], gains[i] > 0 || targets[i] > 0 else {
            sync.style = nil
            sync.energy = 0
            syncTimer?.invalidate(); syncTimer = nil
            return
        }
        if sync.style != st { sync.style = st; sync.bpm = Ambience.bpm(for: st) }
        let fade = Double(players[i].volume)
        var curve: Double = 1
        if let e = energyCurves[st], !e.isEmpty {
            let f = Int(musicPosition() * AmbienceSynth.energyRate) % e.count
            curve = Double(e[max(0, f)])
        }
        sync.energy = max(0, min(1, fade * curve))
        if syncTimer == nil {
            let t = Timer(timeInterval: 1.0 / 15.0, repeats: true) { [weak self] _ in self?.updateSync() }
            RunLoop.main.add(t, forMode: .common)
            syncTimer = t
        }
    }

    private func applyVolume(_ v: Double) {
        hub.ambienceMixer.outputVolume = AudioHub.gain(v, curve: 1.3)
    }

    private func recoverFromConfigChange() {
        // The engine stopped; players lost their schedules. Restart whatever should be audible.
        for i in players.indices {
            players[i].stop()
            gains[i] = 0; targets[i] = 0; playerStyle[i] = nil
            players[i].volume = 0
        }
        current = nil
        posAnchor = nil
        updateSync()
        refresh()
    }

    // MARK: Buffers

    private func withBuffer(_ style: AmbienceStyle, _ done: @escaping (AVAudioPCMBuffer) -> Void) {
        if let b = cache[style] { done(b); return }
        pendingDone[style, default: []].append(done)
        guard !generating.contains(style) else { return }
        generating.insert(style)
        let format = hub.stereoFormat
        genQueue.async { [weak self] in
            // Rendering a loop costs ~30s of CPU; it's deterministic, so keep the result on disk.
            let loop: StereoLoop
            if let cached = Ambience.loadCached(style) { loop = cached }
            else {
                guard let fresh = AmbienceSynth.render(style) else { return }
                Ambience.saveCached(fresh, style)
                loop = fresh
            }
            let buf = Ambience.makeBuffer(loop, format: format)
            DispatchQueue.main.async {
                guard let self else { return }
                self.generating.remove(style)
                // Keep memory bounded: a rendered loop is ~35 MB, so hold only what's audible.
                self.trimCache(keeping: [style])
                self.cache[style] = buf
                self.energyCurves[style] = loop.energy
                let cbs = self.pendingDone.removeValue(forKey: style) ?? []
                cbs.forEach { $0(buf) }
            }
        }
    }
    private func trimCache(keeping keep: Set<AmbienceStyle>) {
        for k in cache.keys where !keep.contains(k) {
            cache[k] = nil
            energyCurves[k] = nil
        }
    }
    private var pendingDone: [AmbienceStyle: [(AVAudioPCMBuffer) -> Void]] = [:]

    // MARK: Disk cache (~/Library/Caches/NotchFish/ambience-v<N>-<style>.loop)

    private static func cacheURL(_ style: AmbienceStyle) -> URL {
        let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("NotchFish", isDirectory: true)
        return dir.appendingPathComponent("ambience-v\(AmbienceSynth.cacheVersion)-\(style.rawValue).loop")
    }

    /// Layout: [count: Int64][energyCount: Int64][l: Float × count][r: Float × count][energy: Float × energyCount]
    static func saveCached(_ loop: StereoLoop, _ style: AmbienceStyle) {
        let url = cacheURL(style)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        var data = Data()
        var n = Int64(loop.count), e = Int64(loop.energy.count)
        withUnsafeBytes(of: &n) { data.append(contentsOf: $0) }
        withUnsafeBytes(of: &e) { data.append(contentsOf: $0) }
        loop.l.withUnsafeBytes { data.append(contentsOf: $0) }
        loop.r.withUnsafeBytes { data.append(contentsOf: $0) }
        loop.energy.withUnsafeBytes { data.append(contentsOf: $0) }
        try? data.write(to: url, options: .atomic)
    }

    static func loadCached(_ style: AmbienceStyle) -> StereoLoop? {
        guard let data = try? Data(contentsOf: cacheURL(style), options: .alwaysMapped), data.count >= 16 else { return nil }
        return data.withUnsafeBytes { raw -> StereoLoop? in
            let n = Int(raw.loadUnaligned(fromByteOffset: 0, as: Int64.self))
            let e = Int(raw.loadUnaligned(fromByteOffset: 8, as: Int64.self))
            let f = MemoryLayout<Float>.size
            guard n > 0, e >= 0, data.count == 16 + (2 * n + e) * f else { return nil }
            var loop = StereoLoop(count: n)
            loop.l.withUnsafeMutableBytes { $0.copyMemory(from: UnsafeRawBufferPointer(rebasing: raw[16 ..< 16 + n * f])) }
            loop.r.withUnsafeMutableBytes { $0.copyMemory(from: UnsafeRawBufferPointer(rebasing: raw[16 + n * f ..< 16 + 2 * n * f])) }
            loop.energy = [Float](repeating: 0, count: e)
            loop.energy.withUnsafeMutableBytes { $0.copyMemory(from: UnsafeRawBufferPointer(rebasing: raw[16 + 2 * n * f ..< data.count])) }
            return loop
        }
    }

    static func makeBuffer(_ loop: StereoLoop, format: AVAudioFormat) -> AVAudioPCMBuffer {
        let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(loop.count))!
        b.frameLength = AVAudioFrameCount(loop.count)
        let l = b.floatChannelData![0], r = b.floatChannelData![1]
        loop.l.withUnsafeBufferPointer { src in l.update(from: src.baseAddress!, count: loop.count) }
        loop.r.withUnsafeBufferPointer { src in r.update(from: src.baseAddress!, count: loop.count) }
        return b
    }
}
