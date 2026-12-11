import Foundation
import Combine

// Shared contracts between Scene / Notch (Platform) / Window (UI). Owned by the lead.

/// User settings (persisted in UserDefaults).
final class AppSettings: ObservableObject {
    static let shared = AppSettings()
    @Published var soundOn: Bool { didSet { UserDefaults.standard.set(soundOn, forKey: "soundOn") } }
    @Published var hapticsOn: Bool { didSet { UserDefaults.standard.set(hapticsOn, forKey: "hapticsOn") } }
    @Published var pauseOnCamera: Bool { didSet { UserDefaults.standard.set(pauseOnCamera, forKey: "pauseOnCamera") } }
    @Published var showStrip: Bool { didSet { UserDefaults.standard.set(showStrip, forKey: "showStrip") } }
    private init() {
        let d = UserDefaults.standard
        d.register(defaults: ["soundOn": true, "hapticsOn": true, "pauseOnCamera": true, "showStrip": true])
        soundOn = d.bool(forKey: "soundOn")
        hapticsOn = d.bool(forKey: "hapticsOn")
        pauseOnCamera = d.bool(forKey: "pauseOnCamera")
        showStrip = d.bool(forKey: "showStrip")
    }
}

/// Sections of the main window sidebar.
enum MainSection: String, CaseIterable, Identifiable {
    case aquarium, shop, dex, settings
    var id: String { rawValue }
    var title: String {
        switch self {
        case .aquarium: return "Aquarium"
        case .shop: return "Tackle Shop"
        case .dex: return "Fish-dex"
        case .settings: return "Settings"
        }
    }
    var symbol: String {
        switch self {
        case .aquarium: return "fish"
        case .shop: return "bag"
        case .dex: return "book.closed"
        case .settings: return "gearshape"
        }
    }
}
