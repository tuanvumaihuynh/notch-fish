import Foundation

/// Indirection to the audio layer (Scene/Sound + Scene/Ambience), assigned by AppDelegate.
/// Keeps UI compiling independently of the audio implementation.
enum AudioHooks {
    /// Play a short sample at the current SFX volume (after the slider is released).
    static var previewSFX: (() -> Void)?
    /// Audition a soundscape for a few seconds.
    static var previewAmbience: ((AmbienceStyle) -> Void)?
    /// Start/stop the soundscape according to settings + focus state (called at launch).
    static var bootAmbience: (() -> Void)?
}
