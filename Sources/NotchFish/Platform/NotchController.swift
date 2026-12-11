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
    private let skView = PassthroughSKView()
    private let peek: PassthroughHostingView<PeekRoot>
    private let peekState = PeekState()
    private let rim = RimEffects()

    // Geometry (panel coordinates, y-up)
    private var stripHeight: CGFloat = 32
    private var notchWidth: CGFloat = 0
    private var hasNotch = false
    private var collapsedShape = IslandShape(width: 420, height: 32, bottomRadius: 10, ear: 6)
    private var expandedShape = IslandShape(width: 560, height: 150, bottomRadius: 24, ear: 10)
    private var celebrateShape = IslandShape(width: 660, height: 204, bottomRadius: 30, ear: 12)
    private var cx: CGFloat = 0
    private var top: CGFloat = 0

    static let wingCollapsed: CGFloat = 120
    static let wingExpanded: CGFloat = 190
    static let peekHeight: CGFloat = 118
    static let wingCelebrate: CGFloat = 235
    static let celebrateHeight: CGFloat = 172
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

    // Big Catch
    private var celebration: BigCatchView?
    private var celebrating = false             // true from start until the island has left the celebrate shape
    private var celebrationQueue: [CatchResult] = []
    private var celebrateWork: DispatchWorkItem?
    static let celebrateHold: Double = 3.6

    private var morphLayers: [CAShapeLayer] { [islandLayer, rimLayer, maskLayer] + rim.shapeLayers }
    private var currentShape: IslandShape { celebrating ? celebrateShape : expanded ? expandedShape : collapsedShape }

    init(game: Game) {
        self.game = game
        scene = FishScene(size: CGSize(width: 420, height: 32), game: game)
        peek = PassthroughHostingView(rootView: PeekRoot(game: game, state: peekState))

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
        background.layer?.addSublayer(rim.container)
        background.layer?.addSublayer(rimLayer)
        background.layer?.addSublayer(islandLayer)
        root.addSubview(background)

        content.wantsLayer = true
        content.autoresizingMask = [.width, .height]
        content.layer?.mask = maskLayer
        root.addSubview(content)

        skView.preferredFramesPerSecond = 30
        skView.isPaused = true      // unpaused by show(); a hidden strip never renders
        skView.ignoresSiblingOrder = true
        skView.allowsTransparency = false
        // Not added to `content` until show(): an SKView in a window keeps its display link firing
        // at the screen refresh rate even when paused, so a hidden strip must leave the hierarchy.

        peek.sizingOptions = []
        peek.wantsLayer = true
        peek.alphaValue = 0
        content.addSubview(peek)

        root.onMouseDown = { [weak self] p in self?.click(at: p) }

        skView.presentScene(scene)
        relayout()
        installMouseMonitors()

        game.$phaseKind.removeDuplicates().receive(on: RunLoop.main)
            .sink { [weak self] kind in self?.setLuckyGlow(kind == .lucky) }
            .store(in: &cancellables)

        rim.setSkin(game.equippedSkin)
        rim.setEvent(game.activeEvent)
        game.on { [weak self] event in
            if Thread.isMainThread { self?.handle(event) }
            else { DispatchQueue.main.async { self?.handle(event) } }
        }
    }

    private func handle(_ event: GameEvent) {
        switch event {
        case .bigCatch(let r): enqueueBigCatch(r)
        case .skinChanged(let id): rim.setSkin(id)
        case .worldEventStarted(let e): rim.setEvent(e)
        case .worldEventEnded(let e, let tapped):
            if tapped && visible { rim.flash(NSColor(hex: RimEffects.tint(e)), strength: 0.9) }
            rim.setEvent(nil)
        default: break
        }
    }

    deinit {
        monitors.forEach(NSEvent.removeMonitor)
    }

    // MARK: Visibility

    func show() {
        visible = true
        if skView.superview == nil { content.addSubview(skView, positioned: .below, relativeTo: peek) }
        skView.isPaused = false
        panel.orderFrontRegardless()
        rim.setActive(true)
    }

    func hide() {
        visible = false
        cancelCelebration()
        setExpanded(false, animated: false)
        rim.setActive(false)
        panel.ignoresMouseEvents = true
        panel.orderOut(nil)
        skView.isPaused = true   // no rendering while the strip is hidden
        skView.removeFromSuperview()  // …and no display-link callbacks either
    }

    // MARK: Layout

    private var targetScreen: NSScreen? { DisplayPicker.screen(for: AppSettings.shared.displayChoice) }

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
            celebrateShape = IslandShape(width: notchWidth + 2 * Self.wingCelebrate,
                                         height: stripHeight + Self.celebrateHeight, bottomRadius: 30, ear: 12)
        } else {
            hasNotch = false
            notchWidth = 0
            // Same height as a MacBook notch strip, so the fisher is the same size on every screen
            // (an external menu bar is only ~24pt, which shrank the fisher). The island just hangs a bit
            // below the menu bar, like a notch does.
            stripHeight = max(32, min(menuBar, 40))
            collapsedShape = IslandShape(width: 420, height: stripHeight, bottomRadius: stripHeight / 2, ear: 5)
            expandedShape = IslandShape(width: 560, height: stripHeight + Self.peekHeight, bottomRadius: 24, ear: 10)
            celebrateShape = IslandShape(width: 660, height: stripHeight + Self.celebrateHeight, bottomRadius: 30, ear: 12)
        }

        let w = max(expandedShape.width, celebrateShape.width) + 2 * Self.sideMargin
        let h = max(expandedShape.height, celebrateShape.height) + Self.bottomMargin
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

        let shape = currentShape
        let path = shape.path(cx: cx, top: top)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for layer in [islandLayer, rimLayer, maskLayer] {
            layer.removeAnimation(forKey: "morph")
            layer.frame = root.bounds
            layer.path = path
        }
        CATransaction.commit()
        rim.layout(bounds: root.bounds, path: path, cx: cx, top: top, ear: shape.ear)
        celebration?.frame = celebrateFrame
    }

    private var celebrateFrame: NSRect {
        let w = celebrateShape.width
        return NSRect(x: cx - w / 2, y: top - celebrateShape.height, width: w, height: celebrateShape.height - stripHeight)
    }

    private func peekFrame(offset: CGFloat) -> NSRect {
        let w = expandedShape.width
        return NSRect(x: cx - w / 2, y: top - stripHeight - Self.peekHeight + offset, width: w, height: Self.peekHeight)
    }

    // MARK: Expand / collapse

    func setExpanded(_ value: Bool, animated: Bool = true) {
        guard value != expanded, !celebrating else { return }
        expanded = value
        let shape = value ? expandedShape : collapsedShape
        let path = shape.path(cx: cx, top: top)
        peekGeneration += 1
        let gen = peekGeneration

        if animated {
            for layer in morphLayers { morph(layer, to: path, opening: value) }
        } else {
            CATransaction.begin(); CATransaction.setDisableActions(true)
            for layer in morphLayers { layer.removeAnimation(forKey: "morph"); layer.path = path }
            CATransaction.commit()
        }

        if value {
            peekState.visible = true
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
                if !self.expanded { self.peekState.visible = false }
                if self.shownOffline {
                    self.shownOffline = false
                    self.game.offlineReport = nil
                }
            })
        }
    }

    /// Spring the shape from wherever it currently is (presentation value) to the target.
    private func morph(_ layer: CAShapeLayer, to path: CGPath, opening: Bool, burst: Bool = false) {
        let from = layer.presentation()?.path ?? layer.path
        let a = CASpringAnimation(keyPath: "path")
        a.fromValue = from
        a.toValue = path
        a.mass = 1
        a.stiffness = burst ? 260 : opening ? 290 : 340
        a.damping = burst ? 12 : opening ? 19 : 26   // Big Catch overshoots; peek has a touch of bounce; close is crisp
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
        rim.setLucky(on)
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
    private var hitRectOnScreen: CGRect { hitRectOnScreen(for: currentShape) }

    private func hitRectOnScreen(for shape: IslandShape) -> CGRect {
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
        if celebrating { return }   // the celebration decides what happens when it ends
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.hovering == inside, !self.celebrating else { return }
            self.setExpanded(inside)
        }
        hoverWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (inside ? 0.15 : 0.35), execute: work)
    }

    private func click(at p: NSPoint) {
        let shape = currentShape
        guard shape.path(cx: cx, top: top).contains(p) || shape.rect(cx: cx, top: top).contains(p) else { return }
        hoverWork?.cancel()
        if game.claimLucky() {
        } else if game.tapEvent() {
        } else {
            MainWindowController.shared.show()
        }
        suppressUntilExit = true
        if celebrating { endCelebration(skipQueue: true, toPeek: false) } else { setExpanded(false) }
    }

    // MARK: Big Catch

    private func enqueueBigCatch(_ r: CatchResult) {
        guard visible else { return }
        if celebrating {
            celebrationQueue.append(r)
            if celebrationQueue.count > 3 { celebrationQueue.removeFirst() }
            return
        }
        startCelebration(r)
    }

    private func startCelebration(_ r: CatchResult) {
        hoverWork?.cancel()
        let wasCelebrating = celebrating
        celebrating = true

        // Drop the peek card instantly; the celebration takes the whole island.
        if expanded {
            expanded = false
            peekGeneration += 1
            peek.alphaValue = 0
            peekState.visible = false
        }
        if !wasCelebrating {
            let path = celebrateShape.path(cx: cx, top: top)
            for layer in morphLayers { morph(layer, to: path, opening: true, burst: true) }
        }

        let v = BigCatchView(frame: celebrateFrame)
        content.addSubview(v)
        v.play(r, skinID: game.equippedSkin)
        celebration = v

        let rarity = r.species.rarity
        rim.flash(r.lucky && rarity < .epic ? NSColor(hex: 0xFFC94D) : rarity.nsColor)
        CharacterAudio.shared.play(.bigCatch, skin: game.equippedSkin)

        celebrateWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.endCelebration(skipQueue: false, toPeek: true) }
        celebrateWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.celebrateHold, execute: work)
    }

    /// Ends the current celebration: plays the next queued one, or springs back to the peek (cursor inside)
    /// or the collapsed strip.
    private func endCelebration(skipQueue: Bool, toPeek: Bool) {
        guard celebrating else { return }
        celebrateWork?.cancel()
        celebration?.dismiss {}
        celebration = nil
        if skipQueue { celebrationQueue.removeAll() }

        if let next = celebrationQueue.first {
            celebrationQueue.removeFirst()
            let work = DispatchWorkItem { [weak self] in
                guard let self, self.celebrating, self.visible else { return }
                self.startCelebration(next)
            }
            celebrateWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: work)
            return
        }

        celebrating = false
        let inside = hitRectOnScreen(for: expandedShape).contains(NSEvent.mouseLocation)
        hovering = inside
        panel.ignoresMouseEvents = !inside
        if toPeek && inside && !suppressUntilExit {
            setExpanded(true)
        } else {
            let path = collapsedShape.path(cx: cx, top: top)
            for layer in morphLayers { morph(layer, to: path, opening: false) }
        }
    }

    private func cancelCelebration() {
        celebrateWork?.cancel()
        celebrationQueue.removeAll()
        celebration?.removeFromSuperview()
        celebration = nil
        if celebrating {
            celebrating = false
            let path = collapsedShape.path(cx: cx, top: top)
            CATransaction.begin(); CATransaction.setDisableActions(true)
            for layer in morphLayers { layer.removeAnimation(forKey: "morph"); layer.path = path }
            CATransaction.commit()
        }
    }

    // MARK: Debug snapshots

    #if DEBUG
    /// Renders the rim / Big Catch states offscreen (CALayer.render: model values only, so emitters and 3-D
    /// transforms are approximated by `BigCatchView.debugFreeze`). Used by `NOTCHFISH_RENDER_FX=<dir>`.
    func debugRender(to dir: URL) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        rim.setActive(true)
        func setShape(_ shape: IslandShape) {
            let path = shape.path(cx: cx, top: top)
            CATransaction.begin(); CATransaction.setDisableActions(true)
            for l in morphLayers { l.removeAllAnimations(); l.path = path }
            CATransaction.commit()
        }
        func snap(_ name: String) {
            CATransaction.flush()
            let b = root.bounds, k: CGFloat = 2
            guard let ctx = CGContext(data: nil, width: Int(b.width * k), height: Int(b.height * k), bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            ctx.scaleBy(x: k, y: k)
            // Fake desktop + menu bar so the glow has something to sit on.
            ctx.setFillColor(NSColor(hex: 0x3B5A78).cgColor); ctx.fill(b)
            ctx.setFillColor(NSColor(hex: 0xD9DDE3, alpha: 0.85).cgColor)
            ctx.fill(CGRect(x: 0, y: b.maxY - stripHeight, width: b.width, height: stripHeight))
            root.layer?.render(in: ctx)
            guard let img = ctx.makeImage() else { return }
            let rep = NSBitmapImageRep(cgImage: img)
            try? rep.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent(name + ".png"))
        }

        setShape(collapsedShape)
        rim.setSkin(Skins.defaultID); snap("rim_default")
        rim.setSkin("fan_suneo"); snap("rim_rare")
        rim.setSkin("fan_bombardiro"); snap("rim_legendary")
        rim.setSkin("fan_doraemon"); snap("rim_mythic")
        rim.setSkin(Skins.defaultID)
        rim.setLucky(true); snap("lucky_marquee"); rim.setLucky(false)
        rim.setEvent(.goldenHour); snap("event_goldenhour"); rim.setEvent(nil)

        celebrating = true
        setShape(celebrateShape)
        for (skin, rarity) in [("fan_nobita", Rarity.epic), ("fan_doraemon", .mythic), ("angler", .legendary)] {
            guard let sp = Catalog.species.first(where: { $0.rarity == rarity }) else { continue }
            let r = CatchResult(speciesID: sp.id, weightKg: 3, gold: 100, lucky: false, isNew: true, date: Date())
            rim.setSkin(skin)
            let v = BigCatchView(frame: celebrateFrame)
            content.addSubview(v)
            v.play(r, skinID: skin, animated: false)
            v.debugFreeze()
            snap("bigcatch_\(skin)")
            v.removeFromSuperview()
        }
        celebrating = false
    }
    #endif
}
