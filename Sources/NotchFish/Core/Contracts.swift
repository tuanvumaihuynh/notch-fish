import Foundation
import Combine

// Shared contracts between Scene / Notch (Platform) / Window (UI). Owned by the lead.

/// Background music sources: three synthesized soundscapes, the user's own files, YouTube links, or off.
enum AmbienceStyle: String, CaseIterable, Identifiable {
    case lofi, rain, pond, mine, youtube, off
    var id: String { rawValue }
    var title: String {
        switch self {
        case .lofi: return "Lo-fi"
        case .rain: return "Rain"
        case .pond: return "Night pond"
        case .mine: return "My Music"
        case .youtube: return "YouTube"
        case .off: return "Off"
        }
    }
    var symbol: String {
        switch self {
        case .lofi: return "music.note"
        case .rain: return "cloud.rain"
        case .pond: return "moon.stars"
        case .mine: return "music.note.list"
        case .youtube: return "play.rectangle.fill"
        case .off: return "speaker.slash"
        }
    }
    /// Generated on the Mac by AmbienceSynth (vs. played from files / YouTube).
    var isSynth: Bool { self == .lofi || self == .rain || self == .pond }
    /// Played by MusicPlayer from a track queue.
    var isPlaylist: Bool { self == .mine || self == .youtube }
}

/// User settings (persisted in UserDefaults).
final class AppSettings: ObservableObject {
    static let shared = AppSettings()
    @Published var soundOn: Bool { didSet { d.set(soundOn, forKey: "soundOn") } }
    @Published var hapticsOn: Bool { didSet { d.set(hapticsOn, forKey: "hapticsOn") } }
    @Published var pauseOnCamera: Bool { didSet { d.set(pauseOnCamera, forKey: "pauseOnCamera") } }
    @Published var showStrip: Bool { didSet { d.set(showStrip, forKey: "showStrip") } }

    /// 0...1 volume for game sound effects (catch chime, splash…).
    @Published var sfxVolume: Double { didSet { d.set(sfxVolume, forKey: "sfxVolume") } }
    /// 0...1 volume for the background soundscape.
    @Published var ambienceVolume: Double { didSet { d.set(ambienceVolume, forKey: "ambienceVolume") } }
    @Published var ambienceStyle: AmbienceStyle { didSet { d.set(ambienceStyle.rawValue, forKey: "ambienceStyle") } }
    /// Music play/pause (Music page & menu). Music plays when soundOn && musicPlaying && style != .off.
    @Published var musicPlaying: Bool { didSet { d.set(musicPlaying, forKey: "musicPlaying") } }
    /// Which display hosts the strip: "auto" (the notched built-in screen, else the menu-bar screen),
    /// "primary" (the screen with the menu bar), or "id:<CGDirectDisplayID>".
    @Published var displayChoice: String { didSet { d.set(displayChoice, forKey: "displayChoice") } }


    private let d = UserDefaults.standard

    private init() {
        let d = UserDefaults.standard
        d.register(defaults: [
            "soundOn": true, "hapticsOn": true, "pauseOnCamera": true, "showStrip": true,
            "sfxVolume": 0.8, "ambienceVolume": 0.5, "ambienceStyle": AmbienceStyle.lofi.rawValue,
            "musicPlaying": true, "displayChoice": "auto",
        ])
        soundOn = d.bool(forKey: "soundOn")
        hapticsOn = d.bool(forKey: "hapticsOn")
        pauseOnCamera = d.bool(forKey: "pauseOnCamera")
        showStrip = d.bool(forKey: "showStrip")
        sfxVolume = d.double(forKey: "sfxVolume")
        ambienceVolume = d.double(forKey: "ambienceVolume")
        ambienceStyle = AmbienceStyle(rawValue: d.string(forKey: "ambienceStyle") ?? "") ?? .lofi
        musicPlaying = d.bool(forKey: "musicPlaying")
        displayChoice = d.string(forKey: "displayChoice") ?? "auto"
    }
}

/// Sections of the main window sidebar.
enum MainSection: String, CaseIterable, Identifiable {
    case aquarium, music, wardrobe, shop, dex, settings
    var id: String { rawValue }
    var title: String {
        switch self {
        case .aquarium: return "Aquarium"
        case .music: return "Music"
        case .wardrobe: return "Wardrobe"
        case .shop: return "Tackle Shop"
        case .dex: return "Fish-dex"
        case .settings: return "Settings"
        }
    }
    var symbol: String {
        switch self {
        case .aquarium: return "fish"
        case .music: return "music.note"
        case .wardrobe: return "tshirt"
        case .shop: return "bag"
        case .dex: return "book.closed"
        case .settings: return "gearshape"
        }
    }
}
