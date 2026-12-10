import Foundation
import Combine

// Shared contracts between Scene / UI / Platform. Owned by the lead; don't change signatures.

/// User settings (persisted in UserDefaults).
final class AppSettings: ObservableObject {
    static let shared = AppSettings()
    @Published var soundOn: Bool { didSet { UserDefaults.standard.set(soundOn, forKey: "soundOn") } }
    @Published var hapticsOn: Bool { didSet { UserDefaults.standard.set(hapticsOn, forKey: "hapticsOn") } }
    @Published var pauseOnCamera: Bool { didSet { UserDefaults.standard.set(pauseOnCamera, forKey: "pauseOnCamera") } }
    private init() {
        let d = UserDefaults.standard
        d.register(defaults: ["soundOn": true, "hapticsOn": true, "pauseOnCamera": true])
        soundOn = d.bool(forKey: "soundOn")
        hapticsOn = d.bool(forKey: "hapticsOn")
        pauseOnCamera = d.bool(forKey: "pauseOnCamera")
    }
}

enum DrawerTab: String, CaseIterable, Identifiable {
    case shop, expedition, gacha, dex
    var id: String { rawValue }
    var title: String { ["Shop", "Expedition", "Gacha", "Fish-dex"][DrawerTab.allCases.firstIndex(of: self)!] }
}

/// Keys the platform layer forwards to the drawer while in keyboard focus mode.
enum DrawerKey: Equatable { case left, right, up, down, enter, space, escape, reroll, number(Int), tab }

/// Drawer UI state, owned by the platform's PanelController and shared with DrawerView.
final class DrawerModel: ObservableObject {
    @Published var tab: DrawerTab = .shop
    @Published var keyboardActive = false   // focus mode via hotkey
    @Published var cursor = 0               // keyboard selection index within current tab
    @Published var expanded = false
    /// Set by platform: collapse drawer & return focus to previous app.
    var requestClose: (() -> Void)?
}
