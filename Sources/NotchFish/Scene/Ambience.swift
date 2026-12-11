import AVFoundation
import Combine

/// Background soundscape (lo-fi / rain / night pond), all procedurally generated.
/// Decides on its own whether to play: soundOn && style != .off && (ambienceAlways || focusing).
/// Reacts live to settings and the focus timer with smooth fades.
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
            s.$ambienceAlways.map { _ in () }.eraseToAnyPublisher(),
            s.$soundOn.map { _ in () }.eraseToAnyPublisher(),
            FocusTimer.shared.$mode.map { _ in () }.eraseToAnyPublisher(),
            FocusTimer.shared.$paused.map { _ in () }.eraseToAnyPublisher()
        )
        .receive(on: DispatchQueue.main)
        .sink { [weak self] in self?.refresh() }
        .store(in: &cancellables)

        FocusTimer.shared.on { [weak self] e in
            DispatchQueue.main.async {
                switch e {
                case .started(.focus): Sound.shared.play(.focusStart)
                case .finished(.focus): Sound.shared.play(.focusEnd)
                case .finished(.shortBreak), .finished(.longBreak): Sound.shared.play(.breakEnd)
                default: break
                }
                self?.refresh()
            }
        }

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

    /// Audition a style for a few seconds, then fall back to whatever should be playing.
    func preview(_ style: AmbienceStyle) {
        guard style != .off else { return }
        previewStyle = style
        previewWork?.cancel()
        refresh()
        // If it's already buffered, the timer starts now; otherwise when playback starts.
        if cache[style] != nil { schedulePreviewEnd() }
    }

    /// Re-evaluate whether (and what) to play.
    func refresh() {
        guard Thread.isMainThread else { DispatchQueue.main.async { self.refresh() }; return }
        let shouldPlay = enabled && settings.soundOn && settings.ambienceStyle != .off
            && (settings.ambienceAlways || FocusTimer.shared.isFocusing)
        let desired: AmbienceStyle? = settings.soundOn ? (previewStyle ?? (shouldPlay ? settings.ambienceStyle : nil)) : nil
        transition(to: desired)
    }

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
        playerStyle[idx] = style
        targets[idx] = 1
        current = idx
        startFade()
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
                if !self.isPlaying { self.hub.scheduleIdle(after: 1) }
            }
        }
        RunLoop.main.add(t, forMode: .common)
        fadeTimer = t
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
            guard let loop = AmbienceSynth.render(style) else { return }
            let buf = Ambience.makeBuffer(loop, format: format)
            DispatchQueue.main.async {
                guard let self else { return }
                self.generating.remove(style)
                // Keep memory bounded: the current style plus the most recent other one.
                if self.cache.count >= 2, let evict = self.cache.keys.first(where: { $0 != self.wanted && $0 != style }) {
                    self.cache[evict] = nil
                }
                self.cache[style] = buf
                let cbs = self.pendingDone.removeValue(forKey: style) ?? []
                cbs.forEach { $0(buf) }
            }
        }
    }
    private var pendingDone: [AmbienceStyle: [(AVAudioPCMBuffer) -> Void]] = [:]

    static func makeBuffer(_ loop: StereoLoop, format: AVAudioFormat) -> AVAudioPCMBuffer {
        let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(loop.count))!
        b.frameLength = AVAudioFrameCount(loop.count)
        let l = b.floatChannelData![0], r = b.floatChannelData![1]
        loop.l.withUnsafeBufferPointer { src in l.update(from: src.baseAddress!, count: loop.count) }
        loop.r.withUnsafeBufferPointer { src in r.update(from: src.baseAddress!, count: loop.count) }
        return b
    }
}
