import AppKit
import SpriteKit
import SwiftUI

/// Borderless, non-activating panel that sits above the menu bar.
/// It only becomes key in keyboard focus mode, so clicking the strip never steals typing focus.
final class GamePanel: NSPanel {
    var allowKey = false

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isFloatingPanel = true
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 2)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        hidesOnDeactivate = false
        isMovable = false
        acceptsMouseMovedEvents = true
        isReleasedWhenClosed = false
    }

    override var canBecomeKey: Bool { allowKey }
    override var canBecomeMain: Bool { false }
    // Don't let AppKit push us below the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// Root view: tracks hover for expand/collapse.
final class HoverView: NSView {
    var onHover: ((Bool) -> Void)?
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }
    override func mouseEntered(with event: NSEvent) { onHover?(true) }
    override func mouseExited(with event: NSEvent) { onHover?(false) }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// SKView that reacts to the very first click even though the panel isn't key.
final class StripSKView: SKView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Hosting view that accepts first mouse so drawer buttons work without making the panel key.
final class ClickThroughHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class PanelController {
    let game: Game
    let model = DrawerModel()
    let panel = GamePanel()
    let scene: FishScene

    private let skView = StripSKView()
    private let root = HoverView()
    private let drawer: ClickThroughHostingView<DrawerView>
    private var drawerHeight: CGFloat { DrawerView.preferredHeight }
    private(set) var stripHeight: CGFloat = 32
    private var pending: DispatchWorkItem?
    private var hovering = false
    private(set) var visible = true

    // Keyboard focus mode
    private var previousApp: NSRunningApplication?
    private var keyMonitor: Any?
    private var idleTimer: Timer?
    private static let focusIdleTimeout: TimeInterval = 8

    init(game: Game) {
        self.game = game
        scene = FishScene(size: CGSize(width: 600, height: 32), game: game)
        drawer = ClickThroughHostingView(rootView: DrawerView(game: game, model: model))

        root.wantsLayer = true
        root.layer?.backgroundColor = NSColor.black.cgColor
        root.layer?.cornerRadius = 12
        root.layer?.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner] // bottom corners (non-flipped)
        root.layer?.masksToBounds = true
        root.onHover = { [weak self] inside in self?.hover(inside) }
        panel.contentView = root

        skView.preferredFramesPerSecond = 30
        skView.ignoresSiblingOrder = true
        skView.allowsTransparency = false
        skView.autoresizingMask = [.width, .minYMargin]   // pinned to top, fixed height
        drawer.autoresizingMask = [.width, .height]
        root.addSubview(drawer)
        root.addSubview(skView)
        skView.presentScene(scene)

        model.requestClose = { [weak self] in self?.exitFocusMode() }
        relayout()
    }

    // MARK: Visibility

    func show() {
        visible = true
        panel.orderFrontRegardless()
    }

    func hide() {
        visible = false
        exitFocusMode()
        panel.orderOut(nil)
    }

    func toggleVisible() { visible ? hide() : show() }

    // MARK: Layout

    /// Screen with the notch if there is one, else the main screen.
    private var targetScreen: NSScreen? {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main ?? NSScreen.screens.first
    }

    private func stripFrame() -> (NSRect, ClosedRange<CGFloat>?) {
        guard let screen = targetScreen else { return (.zero, nil) }
        let full = screen.frame
        let inset = screen.safeAreaInsets.top
        let menuBar = full.maxY - screen.visibleFrame.maxY
        stripHeight = inset > 0 ? inset : (menuBar > 0 ? min(menuBar, 40) : 24)

        let wing: CGFloat = 220
        if inset > 0, let l = screen.auxiliaryTopLeftArea, let r = screen.auxiliaryTopRightArea {
            let notchMin = full.minX + l.width
            let notchMax = full.maxX - r.width
            let x = notchMin - wing
            let frame = NSRect(x: x, y: full.maxY - stripHeight,
                               width: (notchMax - notchMin) + wing * 2, height: stripHeight)
            return (frame, (notchMin - x)...(notchMax - x))
        }
        let width: CGFloat = 560
        return (NSRect(x: full.midX - width / 2, y: full.maxY - stripHeight, width: width, height: stripHeight), nil)
    }

    private func targetFrame(expanded: Bool) -> (NSRect, ClosedRange<CGFloat>?) {
        var (f, notch) = stripFrame()
        if expanded { f.origin.y -= drawerHeight; f.size.height += drawerHeight }
        return (f, notch)
    }

    func relayout() {
        let (f, notch) = targetFrame(expanded: model.expanded)
        panel.setFrame(f, display: true)
        skView.frame = NSRect(x: 0, y: f.height - stripHeight, width: f.width, height: stripHeight)
        drawer.frame = NSRect(x: 0, y: 0, width: f.width, height: max(0, f.height - stripHeight))
        scene.size = skView.bounds.size
        scene.notchRange = notch
    }

    // MARK: Expand / collapse

    private func hover(_ inside: Bool) {
        hovering = inside
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            if !inside && self.model.keyboardActive { return } // never collapse while in focus mode
            self.setExpanded(inside)
        }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (inside ? 0.2 : 0.45), execute: work)
    }

    func setExpanded(_ value: Bool, animated: Bool = true) {
        guard value != model.expanded else { return }
        model.expanded = value
        let (f, _) = targetFrame(expanded: value)
        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.18
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().setFrame(f, display: true)
            }
        } else {
            panel.setFrame(f, display: true)
        }
    }

    // MARK: Keyboard focus mode (⌃⌥F)

    func toggleFocusMode() {
        model.keyboardActive ? exitFocusMode() : enterFocusMode()
    }

    func enterFocusMode() {
        guard !model.keyboardActive else { return }
        if !visible { show() }
        let front = NSWorkspace.shared.frontmostApplication
        if front?.bundleIdentifier != Bundle.main.bundleIdentifier { previousApp = front }
        pending?.cancel()
        setExpanded(true)
        model.keyboardActive = true
        panel.allowKey = true
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        installKeyMonitor()
        bumpIdle()
    }

    func exitFocusMode() {
        guard model.keyboardActive else { return }
        model.keyboardActive = false
        removeKeyMonitor()
        idleTimer?.invalidate()
        idleTimer = nil
        panel.resignKey()
        panel.allowKey = false
        if !hovering { setExpanded(false) }
        if let prev = previousApp, !prev.isTerminated {
            prev.activate()
        } else {
            NSApp.hide(nil)
            panel.orderFrontRegardless() // NSApp.hide hides our panel too; bring the strip back
        }
        previousApp = nil
    }

    private func bumpIdle() {
        idleTimer?.invalidate()
        let t = Timer(timeInterval: PanelController.focusIdleTimeout, repeats: false) { [weak self] _ in
            self?.exitFocusMode()
        }
        RunLoop.main.add(t, forMode: .common)
        idleTimer = t
    }

    private func installKeyMonitor() {
        removeKeyMonitor()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.model.keyboardActive else { return event }
            self.bumpIdle()
            guard let key = PanelController.drawerKey(for: event) else { return nil } // swallow everything else
            if self.model.handle(key, game: self.game) { return nil }
            switch key {
            case .escape: self.exitFocusMode()
            case .space: self.game.press()
            default: break
            }
            return nil
        }
    }

    private func removeKeyMonitor() {
        if let m = keyMonitor { NSEvent.removeMonitor(m) }
        keyMonitor = nil
    }

    static func drawerKey(for event: NSEvent) -> DrawerKey? {
        switch event.keyCode {
        case 123: return .left
        case 124: return .right
        case 125: return .down
        case 126: return .up
        case 36, 76: return .enter
        case 49: return .space
        case 53: return .escape
        case 48: return .tab
        default: break
        }
        guard let ch = event.charactersIgnoringModifiers?.lowercased().first else { return nil }
        if ch == "r" { return .reroll }
        if let n = Int(String(ch)), (1...9).contains(n) { return .number(n) }
        return nil
    }
}
