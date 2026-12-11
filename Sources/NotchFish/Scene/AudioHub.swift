import AVFoundation

/// One shared AVAudioEngine for sound effects and the background soundscape.
/// SFX and ambience each get their own mixer so their volumes are independent.
/// The engine pauses itself when nothing is audible so idle CPU stays ~0.
final class AudioHub {
    static let shared = AudioHub()
    static let sampleRate = 44100.0

    let engine = AVAudioEngine()
    let sfxMixer = AVAudioMixerNode()
    let ambienceMixer = AVAudioMixerNode()
    let monoFormat: AVAudioFormat
    let stereoFormat: AVAudioFormat

    /// Returns true while something (the soundscape) needs the engine running.
    var keepAlive: () -> Bool = { false }
    private var configListeners: [() -> Void] = []
    private var idleWork: DispatchWorkItem?

    private init() {
        monoFormat = AVAudioFormat(standardFormatWithSampleRate: AudioHub.sampleRate, channels: 1)!
        stereoFormat = AVAudioFormat(standardFormatWithSampleRate: AudioHub.sampleRate, channels: 2)!
        engine.attach(sfxMixer)
        engine.attach(ambienceMixer)
        engine.connect(sfxMixer, to: engine.mainMixerNode, format: stereoFormat)
        engine.connect(ambienceMixer, to: engine.mainMixerNode, format: stereoFormat)
        engine.mainMixerNode.outputVolume = 1
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine,
                                               queue: .main) { [weak self] _ in
            // Output device changed (headphones, AirPods…). The engine has stopped; let owners reschedule.
            self?.configListeners.forEach { $0() }
        }
    }

    func onConfigurationChange(_ f: @escaping () -> Void) { configListeners.append(f) }

    @discardableResult
    func ensureRunning() -> Bool {
        idleWork?.cancel()
        if engine.isRunning { return true }
        engine.prepare()
        do { try engine.start(); return true } catch { return false }
    }

    /// Pause the engine after `delay` seconds unless something still needs it.
    /// Default is long (60s): restarting the engine blocks the main thread ~100ms, and bites come
    /// every ~10–45s, so pausing after each SFX caused a hitch on nearly every bite.
    func scheduleIdle(after delay: Double = 60) {
        idleWork?.cancel()
        let w = DispatchWorkItem { [weak self] in
            guard let self, !self.keepAlive() else { return }
            self.engine.pause()
        }
        idleWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: w)
    }

    /// Perceptual volume taper (0...1 slider → linear gain).
    static func gain(_ volume: Double, curve: Double) -> Float {
        Float(pow(max(0, min(1, volume)), curve))
    }
}
