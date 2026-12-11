import AppKit
import Combine

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let game = Game.load()
    private(set) var notch: NotchController!
    private var statusItem: NSStatusItem!
    private var camera: CameraMonitor?
    private var tickTimer: Timer?
    private var saveTimer: Timer?
    private var lastTick = CACurrentMediaTime()
    private var cancellables: Set<AnyCancellable> = []
    private let settings = AppSettings.shared

    func applicationDidFinishLaunching(_ notification: Notification) {
        MainWindowController.shared.game = game
        game.applyOffline()

        notch = NotchController(game: game)
        if settings.showStrip { notch.show() }

        setupStatusItem()
        setupTimers()
        setupCamera()
        setupObservers()

        // LEAD: wire — assign the audio hooks once Scene/Sound+Ambience exist:
        //   AudioHooks.previewSFX = { Sound.shared.preview() }
        //   AudioHooks.previewAmbience = { Ambience.shared.preview($0) }
        //   AudioHooks.bootAmbience = { Ambience.shared.refresh() }
        AudioHooks.bootAmbience?()
    }

    func applicationWillTerminate(_ notification: Notification) { game.save() }

    /// Re-opening the app (e.g. from Finder/Spotlight) shows the main window.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        MainWindowController.shared.show()
        return true
    }

    // MARK: Setup

    private func setupTimers() {
        lastTick = CACurrentMediaTime()
        let tick = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            let now = CACurrentMediaTime()
            let dt = min(0.25, now - self.lastTick)
            self.lastTick = now
            self.game.tick(dt)
            let focus = FocusTimer.shared
            focus.tick(dt)
            if self.game.focusBonusActive != focus.isFocusing { self.game.focusBonusActive = focus.isFocusing }
        }
        RunLoop.main.add(tick, forMode: .common)
        tickTimer = tick

        let save = Timer(timeInterval: 15, repeats: true) { [weak self] _ in self?.game.save() }
        RunLoop.main.add(save, forMode: .common)
        saveTimer = save
    }

    private func setupCamera() {
        camera = CameraMonitor { [weak self] running in
            guard let self else { return }
            self.game.cameraPaused = running && self.settings.pauseOnCamera
        }
        camera?.start()
        settings.$pauseOnCamera.dropFirst().sink { [weak self] on in
            self?.game.cameraPaused = on && CameraMonitor.anyCameraRunning()
        }.store(in: &cancellables)
    }

    private func setupObservers() {
        settings.$showStrip.dropFirst().removeDuplicates().receive(on: RunLoop.main).sink { [weak self] on in
            guard let self else { return }
            on ? self.notch.show() : self.notch.hide()
        }.store(in: &cancellables)

        NotificationCenter.default.addObserver(
            self, selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(self, selector: #selector(willSleep), name: NSWorkspace.willSleepNotification, object: nil)
        ws.addObserver(self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
    }

    @objc private func screensChanged() {
        // Screen geometry may settle a moment after the notification.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.notch.relayout() }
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

        let header = NSMenuItem(title: "NotchFish · \(game.gold)g", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(.separator())

        add(menu, "Open NotchFish", #selector(openMain))
        menu.addItem(.separator())
        let focus = FocusTimer.shared
        if focus.isActive {
            let info = NSMenuItem(title: "\(focus.mode.title) · \(FocusTimer.format(focus.remaining)) left\(focus.paused ? " (paused)" : "")",
                                  action: nil, keyEquivalent: "")
            info.isEnabled = false
            menu.addItem(info)
            add(menu, focus.paused ? "Resume Focus" : "Pause Focus", #selector(toggleFocusPause))
            add(menu, focus.mode.isBreak ? "Skip Break" : "Finish Focus Early", #selector(skipFocus))
            add(menu, "Stop Focus", #selector(stopFocus))
        } else {
            add(menu, "Start Focus (\(settings.focusMinutes)m)", #selector(startFocus))
        }
        menu.addItem(.separator())
        add(menu, game.userPaused ? "Resume Fishing" : "Pause Fishing", #selector(togglePause))
        if game.cameraPaused {
            let i = NSMenuItem(title: "Paused while camera is on", action: nil, keyEquivalent: "")
            i.isEnabled = false
            menu.addItem(i)
        }
        add(menu, settings.showStrip ? "Hide Notch Strip" : "Show Notch Strip", #selector(toggleStrip))
        #if DEBUG
        menu.addItem(.separator())
        add(menu, "DEBUG: Grant 5000g", #selector(debugGrant))
        add(menu, "DEBUG: Bite Now", #selector(debugBite))
        #endif
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit NotchFish", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
    }

    private func add(_ menu: NSMenu, _ title: String, _ action: Selector) {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        menu.addItem(item)
    }

    @objc private func openMain() { MainWindowController.shared.show() }
    @objc private func togglePause() { game.togglePause() }
    @objc private func startFocus() { FocusTimer.shared.startFocus() }
    @objc private func toggleFocusPause() { FocusTimer.shared.togglePause() }
    @objc private func skipFocus() { FocusTimer.shared.skip() }
    @objc private func stopFocus() { FocusTimer.shared.stop() }
    @objc private func toggleStrip() { settings.showStrip.toggle() }
    #if DEBUG
    @objc private func debugGrant() { game.debugGrant() }
    @objc private func debugBite() { game.debugBiteNow() }
    #endif
    @objc private func quit() { NSApp.terminate(nil) }
}
