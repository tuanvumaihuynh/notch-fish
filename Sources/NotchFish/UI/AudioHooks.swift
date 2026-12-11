import Foundation

/// Indirection to the audio layer (Scene/Sound + Scene/Ambience), assigned by AppDelegate.
/// Keeps UI compiling independently of the audio implementation.
enum AudioHooks {
    /// Play a short sample at the current SFX volume (after the slider is released).
    static var previewSFX: (() -> Void)?
    /// Audition a soundscape for a few seconds.
    static var previewAmbience: ((AmbienceStyle) -> Void)?
    /// Start the soundscape according to settings (called at launch).
    static var bootAmbience: (() -> Void)?
}

/// Music transport. Ambience observes AppSettings (musicPlaying / ambienceStyle / soundOn) and reacts itself,
/// so the UI only changes settings.
enum MusicControl {
    static var settings: AppSettings { AppSettings.shared }

    /// True when music should currently be audible.
    static var isOn: Bool { settings.soundOn && settings.musicPlaying && settings.ambienceStyle != .off }

    static func togglePlay() {
        if settings.ambienceStyle == .off {
            settings.ambienceStyle = .lofi
            settings.musicPlaying = true
        } else {
            settings.musicPlaying.toggle()
        }
        if settings.musicPlaying && !settings.soundOn { settings.soundOn = true }
    }

    /// Selecting a style starts playing it (`.off` stops the music).
    static func select(_ style: AmbienceStyle) {
        settings.ambienceStyle = style
        if style != .off {
            settings.musicPlaying = true
            if !settings.soundOn { settings.soundOn = true }
        }
    }
}

extension AmbienceStyle {
    /// One-line description for cards.
    var blurb: String {
        switch self {
        case .lofi: return "Warm Rhodes chords, soft drums, vinyl dust."
        case .rain: return "Steady rain on the dock, distant thunder."
        case .pond: return "Crickets, frogs and lapping water."
        case .mine: return "Your own songs, from files on this Mac."
        case .youtube: return "Paste a YouTube or YT Music link."
        case .off: return "Silence. Just the splashes."
        }
    }
    /// Gradient colors (hex) for the artwork.
    var palette: (UInt32, UInt32) {
        switch self {
        case .lofi: return (0xF2A65A, 0x7B4FD6)
        case .rain: return (0x4A90C2, 0x1B2E4A)
        case .pond: return (0x2E8B7A, 0x0D1F3A)
        case .mine: return (0xE86A9A, 0x3B2A6E)
        case .youtube: return (0xFF4B4B, 0x5A1028)
        case .off: return (0x3A4452, 0x161C24)
        }
    }
}
