import AppKit
import Combine
import SpriteKit
import SwiftUI

// MARK: - Window & passthrough views

/// Borderless, non-activating panel above the menu bar. Never becomes key, never resizes while animating.
final class NotchPanel: NSPanel {
    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isFloatingPanel = true
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 2)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        hidesOnDeactivate = false
        isMovable = false
        isReleasedWhenClosed = false
        acceptsMouseMovedEvents = true
        ignoresMouseEvents = true
    }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// SKView that never takes mouse events — the island root handles clicks.
final class PassthroughSKView: SKView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

final class PassthroughHostingView<Content: View>: NSHostingView<Content> {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

final class IslandRootView: NSView {
    var onMouseDown: ((NSPoint) -> Void)?
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { onMouseDown?(convert(event.locationInWindow, from: nil)) }
}

// MARK: - Island geometry

struct IslandShape {
    var width: CGFloat
    var height: CGFloat
    var bottomRadius: CGFloat
    var ear: CGFloat          // concave flare where the island meets the screen top

    /// Notch-hugging pill in y-up coordinates: flat top at `top`, centered on `cx`.
    /// Always the same segment structure so CASpringAnimation can interpolate between any two shapes.
    func path(cx: CGFloat, top: CGFloat) -> CGPath {
        let l = cx - width / 2, r = cx + width / 2, b = top - height
        let e = max(0.01, min(ear, height / 2))
        let rad = max(0.01, min(bottomRadius, height - e, width / 2))
        let k: CGFloat = 0.4477 // 1 - 0.5523 (cubic circle approximation)
        let p = CGMutablePath()
        p.move(to: CGPoint(x: l - e, y: top))
        p.addQuadCurve(to: CGPoint(x: l, y: top - e), control: CGPoint(x: l, y: top))
        p.addLine(to: CGPoint(x: l, y: b + rad))
        p.addCurve(to: CGPoint(x: l + rad, y: b), control1: CGPoint(x: l, y: b + rad * k),
                   control2: CGPoint(x: l + rad * k, y: b))
        p.addLine(to: CGPoint(x: r - rad, y: b))
        p.addCurve(to: CGPoint(x: r, y: b + rad), control1: CGPoint(x: r - rad * k, y: b),
                   control2: CGPoint(x: r, y: b + rad * k))
        p.addLine(to: CGPoint(x: r, y: top - e))
        p.addQuadCurve(to: CGPoint(x: r + e, y: top), control: CGPoint(x: r, y: top))
        p.closeSubpath()
        return p
    }

    func rect(cx: CGFloat, top: CGFloat) -> CGRect {
        CGRect(x: cx - width / 2, y: top - height, width: width, height: height)
    }
}

// MARK: - Controller

/// The Dynamic-Island-style strip around the notch: look-only, expands into a peek card on hover,
/// click opens the main window (or claims a Lucky Bite).
final class NotchController {
    let game: Game
    let scene: FishScene

    private let panel = NotchPanel()
    private let root = IslandRootView()
    private let background = NSView()          // hosts the shape layers
    private let content = NSView()             // masked: scene + peek
    private let islandLayer = CAShapeLayer()
    private let rimLayer = CAShapeLayer()      // golden breathing border during Lucky Bites
    private let maskLayer = CAShapeLayer()
    private let focusTrack = CAShapeLayer()    // thin focus-session progress line along the strip's bottom
    private let focusLine = CAShapeLayer()
    private var focusTimer: Timer?
    private let skView = PassthroughSKView()
    private let peek: PassthroughHostingView<PeekView>
    private let peekState = PeekState()

    // Geometry (panel coordinates, y-up)
    private var stripHeight: CGFloat = 32
    private var notchWidth: CGFloat = 0
    private var hasNotch = false
    private var collapsedShape = IslandShape(width: 420, height: 32, bottomRadius: 10, ear: 6)
    private var expandedShape = IslandShape(width: 560, height: 150, bottomRadius: 24, ear: 10)
    private var cx: CGFloat = 0
    private var top: CGFloat = 0

    static let wingCollapsed: CGFloat = 120
    static let wingExpanded: CGFloat = 190
    static let peekHeight: CGFloat = 118
    static let sideMargin: CGFloat = 32        // room for the glow
    static let bottomMargin: CGFloat = 28

    private(set) var expanded = false
    private(set) var visible = false
    private var hovering = false
    private var suppressUntilExit = false
    private var hoverWork: DispatchWorkItem?
    private var peekGeneration = 0
    private var shownOffline = false
    private var monitors: [Any] = []
    private var cancellables: Set<AnyCancellable> = []

    init(game: Game) {
        self.game = game
        scene = FishScene(size: CGSize(width: 420, height: 32), game: game)
        peek = PassthroughHostingView(rootView: PeekView(game: game, state: peekState))

        root.wantsLayer = true
        panel.contentView = root

        background.wantsLayer = true
        background.autoresizingMask = [.width, .height]
        islandLayer.fillColor = NSColor.black.cgColor
        rimLayer.fillColor = nil
        rimLayer.strokeColor = NSColor(hex: 0xFFC94D).cgColor
        rimLayer.lineWidth = 2
        rimLayer.opacity = 0
        rimLayer.shadowColor = NSColor(hex: 0xFFB627).cgColor
        rimLayer.shadowRadius = 10
        rimLayer.shadowOpacity = 0.9
        rimLayer.shadowOffset = .zero
        background.layer?.addSublayer(rimLayer)
        background.layer?.addSublayer(islandLayer)
        root.addSubview(background)

        content.wantsLayer = true
        content.autoresizingMask = [.width, .height]
        content.layer?.mask = maskLayer
        root.addSubview(content)

        skView.preferredFramesPerSecond = 30
        skView.ignoresSiblingOrder = true
        skView.allowsTransparency = false
        content.addSubview(skView)

        peek.sizingOptions = []
        peek.wantsLayer = true
        peek.alphaValue = 0
        content.addSubview(peek)

        for l in [focusTrack, focusLine] {
            l.fillColor = nil
            l.lineWidth = 1.5
            l.lineCap = .round
            l.zPosition = 10
            l.opacity = 0
            content.layer?.addSublayer(l)
        }
        focusTrack.strokeColor = NSColor.white.withAlphaComponent(0.08).cgColor
        focusLine.strokeEnd = 0

        root.onMouseDown = { [weak self] p in self?.click(at: p) }

        skView.presentScene(scene)
        relayout()
        installMouseMonitors()

        game.$phaseKind.removeDuplicates().receive(on: RunLoop.main)
            .sink { [weak self] kind in self?.setLuckyGlow(kind == .lucky) }
            .store(in: &cancellables)

        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.updateFocusLine() }
        RunLoop.main.add(t, forMode: .common)
        focusTimer = t
        FocusTimer.shared.$mode.removeDuplicates().receive(on: RunLoop.main)
            .sink { [weak self] _ in DispatchQueue.main.async { self?.updateFocusLine() } }
            .store(in: &cancellables)
    }

    deinit {
        monitors.forEach(NSEvent.removeMonitor)
        focusTimer?.invalidate()
    }

    // MARK: Visibility

    func show() {
        visible = true
        panel.orderFrontRegardless()
    }

    func hide() {
        visible = false
        setExpanded(false, animated: false)
        panel.ignoresMouseEvents = true
        panel.orderOut(nil)
    }

    // MARK: Layout

    private var targetScreen: NSScreen? {
        NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.main ?? NSScreen.screens.first
    }

    func relayout() {
        guard let screen = targetScreen else { return }
        let full = screen.frame
        let inset = screen.safeAreaInsets.top
        let menuBar = full.maxY - screen.visibleFrame.maxY
        var notchCenter = full.midX

        if inset > 0, let l = screen.auxiliaryTopLeftArea, let r = screen.auxiliaryTopRightArea {
            hasNotch = true
            stripHeight = inset
            let notchMin = full.minX + l.width
            let notchMax = full.maxX - r.width
            notchWidth = max(0, notchMax - notchMin)
            notchCenter = (notchMin + notchMax) / 2
            collapsedShape = IslandShape(width: notchWidth + 2 * Self.wingCollapsed, height: stripHeight,
                                         bottomRadius: 10, ear: 6)
            expandedShape = IslandShape(width: notchWidth + 2 * Self.wingExpanded,
                                        height: stripHeight + Self.peekHeight, bottomRadius: 24, ear: 10)
        } else {
            hasNotch = false
            notchWidth = 0
            stripHeight = menuBar > 0 ? min(menuBar, 40) : 24
            collapsedShape = IslandShape(width: 420, height: stripHeight, bottomRadius: stripHeight / 2, ear: 5)
            expandedShape = IslandShape(width: 560, height: stripHeight + Self.peekHeight, bottomRadius: 24, ear: 10)
        }

        let w = expandedShape.width + 2 * Self.sideMargin
        let h = expandedShape.height + Self.bottomMargin
        panel.setFrame(NSRect(x: notchCenter - w / 2, y: full.maxY - h, width: w, height: h), display: false)
        root.frame = NSRect(x: 0, y: 0, width: w, height: h)
        background.frame = root.bounds
        content.frame = root.bounds
        cx = w / 2
        top = h

        // Scene: collapsed strip width, pinned to the top, centered. Never moves.
        let sw = collapsedShape.width
        skView.frame = NSRect(x: cx - sw / 2, y: top - stripHeight, width: sw, height: stripHeight)
        scene.size = skView.bounds.size
        scene.notchRange = hasNotch ? (sw / 2 - notchWidth / 2)...(sw / 2 + notchWidth / 2) : nil

        // Peek: fixed size for the expanded layout, below the strip.
        peek.frame = peekFrame(offset: 0)

        let shape = expanded ? expandedShape : collapsedShape
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for layer in [islandLayer, rimLayer, maskLayer] {
            layer.removeAnimation(forKey: "morph")
            layer.frame = root.bounds
            layer.path = shape.path(cx: cx, top: top)
        }
        CATransaction.commit()
        layoutFocusLine()
    }

    // MARK: Focus progress line

    /// Straight line hugging the flat bottom edge of the collapsed strip (inside the mask, above the scene).
    private func layoutFocusLine() {
        let s = collapsedShape
        let inset = max(s.bottomRadius, 6) + 2
        let y = top - stripHeight + 1
        let path = CGMutablePath()
        path.move(to: CGPoint(x: cx - s.width / 2 + inset, y: y))
        path.addLine(to: CGPoint(x: cx + s.width / 2 - inset, y: y))
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for l in [focusTrack, focusLine] {
            l.frame = content.bounds
            l.path = path
        }
        CATransaction.commit()
        updateFocusLine()
    }

    private func updateFocusLine() {
        let f = FocusTimer.shared
        let active = f.isActive
        let color = f.mode.isBreak ? NSColor(hex: 0xA78BFA) : NSColor(hex: 0x4FD1E8)
        CATransaction.begin()
        CATransaction.setAnimationDuration(active ? 0.9 : 0.4)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .linear))
        focusLine.strokeColor = color.withAlphaComponent(f.paused ? 0.45 : 0.9).cgColor
        focusLine.strokeEnd = active ? CGFloat(min(1, max(0, f.progress))) : 0
        focusLine.opacity = active ? 1 : 0
        focusTrack.opacity = active ? 1 : 0
        CATransaction.commit()
    }

    private func peekFrame(offset: CGFloat) -> NSRect {
        let w = expandedShape.width
        return NSRect(x: cx - w / 2, y: top - stripHeight - Self.peekHeight + offset, width: w, height: Self.peekHeight)
    }

    // MARK: Expand / collapse

    func setExpanded(_ value: Bool, animated: Bool = true) {
        guard value != expanded else { return }
        expanded = value
        let shape = value ? expandedShape : collapsedShape
        let path = shape.path(cx: cx, top: top)
        peekGeneration += 1
        let gen = peekGeneration

        if animated {
            for layer in [islandLayer, rimLayer, maskLayer] { morph(layer, to: path, opening: value) }
        } else {
            CATransaction.begin(); CATransaction.setDisableActions(true)
            for layer in [islandLayer, rimLayer, maskLayer] { layer.removeAnimation(forKey: "morph"); layer.path = path }
            CATransaction.commit()
        }

        if value {
            peekState.refresh()
            if game.offlineReport != nil { shownOffline = true }
            peek.alphaValue = 0
            peek.frame = peekFrame(offset: 8)
            let delay = animated ? 0.07 : 0
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self, self.peekGeneration == gen, self.expanded else { return }
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = animated ? 0.28 : 0
                    ctx.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.3, 1)
                    self.peek.animator().alphaValue = 1
                    self.peek.animator().setFrameOrigin(self.peekFrame(offset: 0).origin)
                }
            }
        } else {
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = animated ? 0.12 : 0
                ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
                peek.animator().alphaValue = 0
            }, completionHandler: { [weak self] in
                guard let self, self.peekGeneration == gen else { return }
                if self.shownOffline {
                    self.shownOffline = false
                    self.game.offlineReport = nil
                }
            })
        }
    }

    /// Spring the shape from wherever it currently is (presentation value) to the target.
    private func morph(_ layer: CAShapeLayer, to path: CGPath, opening: Bool) {
        let from = layer.presentation()?.path ?? layer.path
        let a = CASpringAnimation(keyPath: "path")
        a.fromValue = from
        a.toValue = path
        a.mass = 1
        a.stiffness = opening ? 290 : 340
        a.damping = opening ? 19 : 26          // a touch of bounce on open, crisp on close
        a.initialVelocity = 0
        a.duration = a.settlingDuration
        a.timingFunction = CAMediaTimingFunction(name: .linear)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.path = path
        CATransaction.commit()
        layer.add(a, forKey: "morph")
    }

    // MARK: Lucky glow

    private func setLuckyGlow(_ on: Bool) {
        rimLayer.removeAnimation(forKey: "breathe")
        if on {
            let a = CABasicAnimation(keyPath: "opacity")
            a.fromValue = 0.15
            a.toValue = 0.85
            a.duration = 1.1
            a.autoreverses = true
            a.repeatCount = .infinity
            a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            rimLayer.opacity = 0.5
            rimLayer.add(a, forKey: "breathe")
        } else {
            let a = CABasicAnimation(keyPath: "opacity")
            a.fromValue = rimLayer.presentation()?.opacity ?? rimLayer.opacity
            a.toValue = 0
            a.duration = 0.4
            rimLayer.opacity = 0
            rimLayer.add(a, forKey: "fade")
        }
    }

    // MARK: Mouse

    private func installMouseMonitors() {
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        if let g = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] _ in self?.mouseMoved() }) {
            monitors.append(g)
        }
        if let l = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] e in self?.mouseMoved(); return e }) {
            monitors.append(l)
        }
    }

    /// Island rect for the current state, in screen coordinates (slightly padded, reaching the screen top).
    private var hitRectOnScreen: CGRect {
        let shape = expanded ? expandedShape : collapsedShape
        var r = shape.rect(cx: cx, top: top).insetBy(dx: -2, dy: 0)
        r.size.height += 2
        r.origin.x += panel.frame.minX
        r.origin.y += panel.frame.minY
        return r
    }

    private func mouseMoved() {
        guard visible else { return }
        let inside = hitRectOnScreen.contains(NSEvent.mouseLocation)
        panel.ignoresMouseEvents = !inside
        guard inside != hovering else { return }
        hovering = inside
        if !inside { suppressUntilExit = false }
        hoverWork?.cancel()
        if inside && suppressUntilExit { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.hovering == inside else { return }
            self.setExpanded(inside)
        }
        hoverWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (inside ? 0.15 : 0.35), execute: work)
    }

    private func click(at p: NSPoint) {
        let shape = expanded ? expandedShape : collapsedShape
        guard shape.path(cx: cx, top: top).contains(p) || shape.rect(cx: cx, top: top).contains(p) else { return }
        hoverWork?.cancel()
        if !game.claimLucky() {
            MainWindowController.shared.show()
        }
        suppressUntilExit = true
        setExpanded(false)
    }
}
