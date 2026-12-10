import AppKit
import Carbon
import Combine
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let game = Game.load()
    private(set) var panel: PanelController!
    private var statusItem: NSStatusItem!
    private var camera: CameraMonitor?
    private var tickTimer: Timer?
    private var saveTimer: Timer?
    private var lastTick = CACurrentMediaTime()
    private var cancellables: Set<AnyCancellable> = []
    private let settings = AppSettings.shared

    func applicationDidFinishLaunching(_ notification: Notification) {
        game.applyOffline()
        game.applyDaily()
        // UI sounds: the scene already plays coin / gacha / augment for game events,
        // so only pure-UI interactions are mapped here.
        UISound.play = { name in
            switch name {
            case "tab", "reroll", "equip": Sound.shared.play(.click)
            default: break
            }
        }

        panel = PanelController(game: game)
        panel.show()

        setupStatusItem()
        setupHotKeys()
        setupTimers()
        setupCamera()
        setupObservers()
    }

    func applicationWillTerminate(_ notification: Notification) { game.save() }

    // MARK: Setup

    private func setupTimers() {
        lastTick = CACurrentMediaTime()
        let tick = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            let now = CACurrentMediaTime()
            let dt = min(0.25, now - self.lastTick)
            self.lastTick = now
            self.game.tick(dt)
        }
        RunLoop.main.add(tick, forMode: .common)
        tickTimer = tick

        let save = Timer(timeInterval: 15, repeats: true) { [weak self] _ in self?.game.save() }
        RunLoop.main.add(save, forMode: .common)
        saveTimer = save
    }

    private func setupHotKeys() {
        // ⌃⌥R — reel / hook (works from any app, no focus change)
        HotKeys.shared.register(keyCode: kVK_ANSI_R, modifiers: HotKeys.ctrlOpt) { [weak self] in
            self?.game.press()
        }
        // ⌃⌥` — keyboard focus mode for the drawer
        HotKeys.shared.register(keyCode: kVK_ANSI_Grave, modifiers: HotKeys.ctrlOpt) { [weak self] in
            self?.panel.toggleFocusMode()
        }
    }

    private func setupCamera() {
        camera = CameraMonitor { [weak self] running in
            guard let self else { return }
            self.game.cameraPaused = running && self.settings.pauseOnCamera
        }
        camera?.start()
        settings.$pauseOnCamera.dropFirst().sink { [weak self] on in
            guard let self else { return }
            self.game.cameraPaused = on && CameraMonitor.anyCameraRunning()
        }.store(in: &cancellables)
    }

    private func setupObservers() {
        NotificationCenter.default.addObserver(
            self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(self, selector: #selector(willSleep), name: NSWorkspace.willSleepNotification, object: nil)
        ws.addObserver(self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
        ws.addObserver(self, selector: #selector(screensChanged), name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
    }

    @objc private func screensChanged() {
        // Screen geometry may settle a moment after the notification.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.panel.relayout() }
    }

    @objc private func willSleep() { game.save() }

    @objc private func didWake() {
        game.applyOffline()
        lastTick = CACurrentMediaTime()
        screensChanged()
    }

    // MARK: Status item

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            if let img = NSImage(systemSymbolName: "fish", accessibilityDescription: "NotchFish") {
                img.isTemplate = true
                button.image = img
            } else {
                button.title = "🎣"
            }
        }
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let header = NSMenuItem(title: "NotchFish — \(game.gold)g · \(game.pearls) pearls", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(.separator())

        add(menu, game.userPaused ? "Resume Fishing" : "Pause Fishing", #selector(togglePause))
        if game.cameraPaused {
            let i = NSMenuItem(title: "Paused: camera in use", action: nil, keyEquivalent: "")
            i.isEnabled = false
            menu.addItem(i)
        }
        add(menu, panel.visible ? "Hide Strip" : "Show Strip", #selector(toggleStrip))
        add(menu, "Keyboard Mode (⌃⌥`)", #selector(focusMode))
        menu.addItem(.separator())

        add(menu, "Sound", #selector(toggleSound), on: settings.soundOn)
        add(menu, "Haptics", #selector(toggleHaptics), on: settings.hapticsOn)
        add(menu, "Pause During Calls", #selector(toggleCamera), on: settings.pauseOnCamera)
        add(menu, "Launch at Login", #selector(toggleLogin), on: SMAppService.mainApp.status == .enabled)
        menu.addItem(.separator())

        let help = NSMenuItem(title: "Reel: ⌃⌥R   ·   Keyboard mode: ⌃⌥`", action: nil, keyEquivalent: "")
        help.isEnabled = false
        menu.addItem(help)
        menu.addItem(.separator())

        add(menu, "Reset Progress…", #selector(resetProgress))
        #if DEBUG
        add(menu, "DEBUG: Grant 5000g / 200 pearls", #selector(debugGrant))
        #endif
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit NotchFish", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
    }

    private func add(_ menu: NSMenu, _ title: String, _ action: Selector, on: Bool? = nil) {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        if let on { item.state = on ? .on : .off }
        menu.addItem(item)
    }

    @objc private func togglePause() { game.togglePause() }
    @objc private func toggleStrip() { panel.toggleVisible() }
    @objc private func focusMode() { panel.enterFocusMode() }
    @objc private func toggleSound() { settings.soundOn.toggle() }
    @objc private func toggleHaptics() { settings.hapticsOn.toggle() }
    @objc private func toggleCamera() { settings.pauseOnCamera.toggle() }

    @objc private func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled { try service.unregister() } else { try service.register() }
        } catch {
            showAlert("Couldn't change Launch at Login",
                      "\(error.localizedDescription)\n\nTip: move NotchFish.app to /Applications and try again.")
        }
    }

    @objc private func resetProgress() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = "Reset all progress?"
        alert.informativeText = "Gold, pearls, upgrades, Fish-dex and gacha items will be wiped. This can't be undone."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Reset")
        alert.addButton(withTitle: "Cancel")
        if alert.runModal() == .alertFirstButtonReturn { game.reset() }
    }

    #if DEBUG
    @objc private func debugGrant() { game.debugGrant() }
    #endif

    @objc private func quit() { NSApp.terminate(nil) }

    private func showAlert(_ title: String, _ text: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        alert.runModal()
    }
}
