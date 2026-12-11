import Foundation
import Combine

// Shared contracts between Scene / Notch (Platform) / Window (UI). Owned by the lead.

/// Background soundscape styles (all synthesized, no asset files).
enum AmbienceStyle: String, CaseIterable, Identifiable {
    case lofi, rain, pond, off
    var id: String { rawValue }
    var title: String {
        switch self {
        case .lofi: return "Lo-fi"
        case .rain: return "Rain"
        case .pond: return "Night pond"
        case .off: return "Off"
        }
    }
    var symbol: String {
        switch self {
        case .lofi: return "music.note"
        case .rain: return "cloud.rain"
        case .pond: return "moon.stars"
        case .off: return "speaker.slash"
        }
    }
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
    /// false: soundscape plays only during Focus sessions. true: always on.
    @Published var ambienceAlways: Bool { didSet { d.set(ambienceAlways, forKey: "ambienceAlways") } }

    @Published var focusMinutes: Int { didSet { d.set(focusMinutes, forKey: "focusMinutes") } }
    @Published var breakMinutes: Int { didSet { d.set(breakMinutes, forKey: "breakMinutes") } }
    @Published var longBreakMinutes: Int { didSet { d.set(longBreakMinutes, forKey: "longBreakMinutes") } }
    /// Automatically start the next focus after a break ends.
    @Published var autoContinue: Bool { didSet { d.set(autoContinue, forKey: "autoContinue") } }

    private let d = UserDefaults.standard

    private init() {
        let d = UserDefaults.standard
        d.register(defaults: [
            "soundOn": true, "hapticsOn": true, "pauseOnCamera": true, "showStrip": true,
            "sfxVolume": 0.8, "ambienceVolume": 0.5, "ambienceStyle": AmbienceStyle.lofi.rawValue,
            "ambienceAlways": false, "focusMinutes": 25, "breakMinutes": 5, "longBreakMinutes": 15,
            "autoContinue": false,
        ])
        soundOn = d.bool(forKey: "soundOn")
        hapticsOn = d.bool(forKey: "hapticsOn")
        pauseOnCamera = d.bool(forKey: "pauseOnCamera")
        showStrip = d.bool(forKey: "showStrip")
        sfxVolume = d.double(forKey: "sfxVolume")
        ambienceVolume = d.double(forKey: "ambienceVolume")
        ambienceStyle = AmbienceStyle(rawValue: d.string(forKey: "ambienceStyle") ?? "") ?? .lofi
        ambienceAlways = d.bool(forKey: "ambienceAlways")
        focusMinutes = d.integer(forKey: "focusMinutes")
        breakMinutes = d.integer(forKey: "breakMinutes")
        longBreakMinutes = d.integer(forKey: "longBreakMinutes")
        autoContinue = d.bool(forKey: "autoContinue")
    }
}

/// Sections of the main window sidebar.
enum MainSection: String, CaseIterable, Identifiable {
    case aquarium, focus, shop, dex, settings
    var id: String { rawValue }
    var title: String {
        switch self {
        case .aquarium: return "Aquarium"
        case .focus: return "Focus"
        case .shop: return "Tackle Shop"
        case .dex: return "Fish-dex"
        case .settings: return "Settings"
        }
    }
    var symbol: String {
        switch self {
        case .aquarium: return "fish"
        case .focus: return "timer"
        case .shop: return "bag"
        case .dex: return "book.closed"
        case .settings: return "gearshape"
        }
    }
}
