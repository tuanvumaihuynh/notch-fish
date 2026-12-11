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
        #if DEBUG
        if let dir = ProcessInfo.processInfo.environment["NOTCHFISH_RENDER_FX"] {
            NotchController(game: game).debugRender(to: URL(fileURLWithPath: dir))
            exit(0)
        }
        #endif
        game.applyOffline()

        notch = NotchController(game: game)
        if settings.showStrip { notch.show() }

        setupMainMenu()
        Updates.shared.start()
        setupStatusItem()
        setupTimers()
        setupCamera()
        setupObservers()

        AudioHooks.previewSFX = { Sound.shared.preview() }
        AudioHooks.previewAmbience = { Ambience.shared.preview($0) }
        AudioHooks.bootAmbience = { _ = Sound.shared; Ambience.shared.start() }
        AudioHooks.bootAmbience?()
    }

    func applicationWillTerminate(_ notification: Notification) {
        game.save()
        MusicPlayer.shared.saveResume()
        ExitLog.write("willTerminate")
    }

    /// Always allow quitting (Dock ▸ Quit, ⌘Q) — close any open sheet first so AppKit doesn't stall.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        ExitLog.logTerminateRequest()
        for w in NSApp.windows { if let sheet = w.attachedSheet { w.endSheet(sheet) } }
        game.save()
        return .terminateNow
    }

    /// The app has no menu bar of its own while it's an accessory, but once the main window puts it
    /// in the Dock it needs a real app menu — otherwise ⌘Q / ⌘W do nothing.
    private func setupMainMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem(); main.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Hide NotchFish", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit NotchFish", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        // Edit menu: without it ⌘X/⌘C/⌘V/⌘A/⌘Z don't reach text fields (e.g. the YouTube link box).
        let editItem = NSMenuItem(); main.addItem(editItem)
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu

        let winItem = NSMenuItem(); main.addItem(winItem)
        let winMenu = NSMenu(title: "Window")
        winMenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        winMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        winItem.submenu = winMenu
        NSApp.mainMenu = main
        NSApp.windowsMenu = winMenu
    }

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
        settings.$displayChoice.dropFirst().removeDuplicates().receive(on: RunLoop.main).sink { [weak self] _ in
            DispatchQueue.main.async { self?.notch.relayout() }
        }.store(in: &cancellables)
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
        let musicOn = settings.musicPlaying && settings.ambienceStyle != .off
        add(menu, musicOn ? "Pause Music" : "Play Music", #selector(toggleMusic))
        let styleItem = NSMenuItem(title: "Music Style", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        for style in AmbienceStyle.allCases {
            let i = NSMenuItem(title: style.title, action: #selector(pickStyle(_:)), keyEquivalent: "")
            i.target = self
            i.representedObject = style.rawValue
            i.state = settings.ambienceStyle == style ? .on : .off
            if let img = NSImage(systemSymbolName: style.symbol, accessibilityDescription: nil) { i.image = img }
            sub.addItem(i)
        }
        styleItem.submenu = sub
        menu.addItem(styleItem)
        menu.addItem(.separator())
        add(menu, game.userPaused ? "Resume Fishing" : "Pause Fishing", #selector(togglePause))
        if game.cameraPaused {
            let i = NSMenuItem(title: "Paused while camera is on", action: nil, keyEquivalent: "")
            i.isEnabled = false
            menu.addItem(i)
        }
        add(menu, settings.showStrip ? "Hide Notch Strip" : "Show Notch Strip", #selector(toggleStrip))
        let dispItem = NSMenuItem(title: "Show On Display", action: nil, keyEquivalent: "")
        let dispMenu = NSMenu()
        for (choice, title) in DisplayPicker.options() {
            let i = NSMenuItem(title: title, action: #selector(pickDisplay(_:)), keyEquivalent: "")
            i.target = self
            i.representedObject = choice
            i.state = settings.displayChoice == choice ? .on : .off
            dispMenu.addItem(i)
        }
        dispItem.submenu = dispMenu
        menu.addItem(dispItem)
        #if DEBUG
        menu.addItem(.separator())
        add(menu, "DEBUG: Grant 50,000g", #selector(debugGrant))
        add(menu, "DEBUG: Bite Now", #selector(debugBite))
        add(menu, "DEBUG: Big Catch Now", #selector(debugBigCatch))
        let evItem = NSMenuItem(title: "DEBUG: Event", action: nil, keyEquivalent: "")
        let evMenu = NSMenu()
        for e in WorldEvent.allCases {
            let i = NSMenuItem(title: e.rawValue, action: #selector(debugEvent(_:)), keyEquivalent: "")
            i.target = self
            i.representedObject = e.rawValue
            evMenu.addItem(i)
        }
        evItem.submenu = evMenu
        menu.addItem(evItem)
        #endif
        menu.addItem(.separator())
        if Updates.shared.isEnabled {
            if let v = Updates.shared.available {
                add(menu, "Update to \(v)…", #selector(checkUpdates))
            } else {
                add(menu, "Check for Updates…", #selector(checkUpdates))
            }
        }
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
    @objc private func toggleMusic() { MusicControl.togglePlay() }
    @objc private func pickStyle(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let style = AmbienceStyle(rawValue: raw) else { return }
        MusicControl.select(style)
    }
    @objc private func toggleStrip() { settings.showStrip.toggle() }
    #if DEBUG
    @objc private func debugGrant() { game.debugGrant() }
    @objc private func debugBite() { game.debugBiteNow() }
    @objc private func debugBigCatch() { game.debugBigCatch() }
    @objc private func debugEvent(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let e = WorldEvent(rawValue: raw) else { return }
        game.debugEvent(e)
    }
    #endif
    @objc private func quit() { NSApp.terminate(nil) }
    @objc private func checkUpdates() { Updates.shared.checkForUpdates() }
    @objc private func pickDisplay(_ sender: NSMenuItem) {
        if let c = sender.representedObject as? String { settings.displayChoice = c }
    }
}
