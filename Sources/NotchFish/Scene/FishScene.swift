import SpriteKit
import AppKit

/// The notch strip: a lo-fi pond. A fisher on a little dock (left wing) fishes on his own; catches arc
/// out of the water, through the notch, into the "last catch" slot on the right wing.
/// Reads `game.phase` every frame and reacts to `game.on` events. Never ticks the game, never handles clicks.
final class FishScene: SKScene {
    let game: Game
    /// Notch x-range in scene coordinates (nil on screens without a notch).
    var notchRange: ClosedRange<CGFloat>? { didSet { if built { layout() } } }

    // MARK: Nodes
    private let water = SKSpriteNode()
    private let waterline = SKSpriteNode(color: .white, size: .zero)
    private var glints: [SKSpriteNode] = []
    private var shadows: [(node: SKSpriteNode, speed: CGFloat, depth: CGFloat)] = []
    private var stars: [SKSpriteNode] = []
    private var fireflies: [SKSpriteNode] = []

    private let dock = SKSpriteNode(color: NSColor(hex: 0x6B4F3A), size: .zero)
    private let dockEdge = SKSpriteNode(color: NSColor(hex: 0x8C6A4E), size: .zero)
    private let postL = SKSpriteNode(color: NSColor(hex: 0x4A3628), size: .zero)
    private let postR = SKSpriteNode(color: NSColor(hex: 0x4A3628), size: .zero)
    private let lantern = SKSpriteNode(color: NSColor(hex: 0xFFD27A), size: CGSize(width: 2, height: 2))
    private let lanternGlow = SKSpriteNode(texture: FishArt.glow(0xFFB347, size: 32))
    private let fisher = SKSpriteNode(texture: FishArt.fisher(pulling: false))
    private let rod = SKShapeNode()
    private let line = SKShapeNode()
    private let bobber = SKSpriteNode(texture: FishArt.bobber)
    private let bobberGlow = SKSpriteNode(texture: FishArt.glow(0xFFD166, size: 32))
    private let hooked = SKSpriteNode()
    private let luckyBand = SKSpriteNode(texture: FishArt.glow(0xFFC24D, size: 64))
    private var ripples: [SKShapeNode] = []
    private var nextRipple = 0

    private let flyer = SKSpriteNode()
    private let slot = SKSpriteNode()
    private let slotGlow = SKSpriteNode(texture: FishArt.glow(0xFFFFFF, size: 32))
    private let coin = SKSpriteNode(texture: FishArt.coin)
    private let goldLabel = SKLabelNode(fontNamed: "Menlo-Bold")

    private let dim = SKSpriteNode(color: .black, size: .zero)
    private let dimLabel = SKLabelNode(fontNamed: "Menlo-Bold")

    private struct Particle {
        let node: SKSpriteNode
        var v: CGVector
        var life: Double
        var maxLife: Double
        var gravity: CGFloat
    }
    private var particlePool: [SKSpriteNode] = []
    private var live: [Particle] = []

    // MARK: Layout
    private var built = false
    private var px: CGFloat = 2
    private var waterY: CGFloat = 11
    private var leftEnd: CGFloat = 120
    private var rightStart: CGFloat = 305
    private var fisherX: CGFloat = 26
    private var hand = CGPoint.zero
    private var rodTipRest = CGPoint.zero
    private var bobberRest = CGPoint.zero
    private var slotCenter = CGPoint.zero
    private let inset: CGFloat = 12

    // MARK: Animation state
    private var time: Double = 0
    private var lastUpdate: TimeInterval = 0
    private var lastKind: PhaseKind?
    private var castT: Double = 1            // 0→1 while the bobber flies out
    private var reelT: Double = 1            // 0→1 while the bobber returns to the rod tip
    private var reelFrom = CGPoint.zero
    private var bobberPos = CGPoint.zero
    private var slack: CGFloat = 3
    private var flight: (t: Double, dur: Double, from: CGPoint, ctrl: CGPoint, to: CGPoint,
                         result: CatchResult, trailAcc: Double)?
    private var hop: (t: Double, from: CGPoint)?
    private var displayedGold: Double = -1
    private var pendingGold = 0              // gold of a catch still in flight (not yet shown)
    private var moteAcc: Double = 0
    private var rippleAcc: Double = 0
    private var lastNight: Bool?
    private var nightCheck: Double = 0
    private var lastPaused = false
    private var lastFPS = 0

    // Fisher (skin) animation
    private var skin: SkinFrames = SkinArt.frames(Skins.defaultID)
    private var skinID = ""
    private var fpx: CGFloat = 1.5               // fisher pixel scale (1.5pt = 3 device px on Retina)
    private var dockTop: CGFloat = 11
    private var fisherCenterX: CGFloat = 30
    private var breathAcc: Double = 0
    private var breathIndex = 0
    private var blinkIn = Double.random(in: 2...6)
    private var blinkHold: Double = 0
    private var fidget: (frames: [SKTexture], i: Int, acc: Double)?
    private var fidgetIn = Double.random(in: 6...14)
    private var shakeT: Double = 1
    private var shakeIn = Double.random(in: 15...30)
    private var gridFidgets: [[SKTexture]] = []     // non-empty fidget clips (precomputed: no per-frame filtering)

    // AI-art fisher (Gemini frames: character + dock + painted rod; the live line attaches at the painted tip)
    private var art: ArtFrames?
    private var artFrame: ArtFrame?
    private var artScale: CGFloat = 0.5             // 64px → 32pt (native Retina pixels)
    private var artIdle = 0
    private var artIdleIn: Double = 1.8
    private var artHopT: Double = 1                 // squash/hop fidget for skins without a fidget frame
    private var artTip = CGPoint.zero

    // Ambient life & music
    private var fx: MusicFX!
    private var critter: Critter!
    private let jumper = SKSpriteNode(texture: FishArt.silhouette(.small, color: 0x9CC3E6))
    private var jump: (t: Double, x: CGFloat, splashed: Bool)?
    private var jumpIn = Double.random(in: 20...45)
    private var music = MusicSnap()
    private var world: WorldFX!
    private var waterlineBase: CGFloat = 0.7

    // MARK: Init

    init(size: CGSize, game: Game) {
        self.game = game
        super.init(size: size)
        backgroundColor = .black
        scaleMode = .resizeFill
        anchorPoint = .zero
        isUserInteractionEnabled = false
        build()
        applySkin(game.equippedSkin, animated: false)
        built = true
        layout()
        if let last = game.lastCatch { setSlot(last.species, animated: false) }
        game.on { [weak self] e in self?.handle(e) }
    }

    required init?(coder: NSCoder) { fatalError() }

    override func didChangeSize(_ oldSize: CGSize) { if built { layout() } }

    // Clicks belong to the island (Notch layer), not the scene.
    override func mouseDown(with event: NSEvent) { nextResponder?.mouseDown(with: event) }

    // MARK: Build

    private func build() {
        water.anchorPoint = .zero
        water.zPosition = 0
        addChild(water)
        waterline.anchorPoint = .zero
        waterline.zPosition = 3
        addChild(waterline)

        for _ in 0..<26 {
            let g = SKSpriteNode(color: NSColor(hex: 0xBFE3FF), size: CGSize(width: 2, height: 1))
            g.anchorPoint = .zero
            g.zPosition = 3
            addChild(g)
            glints.append(g)
        }
        let shapes: [FishShape] = [.small, .long, .round, .small, .eel]
        let speeds: [CGFloat] = [5, -7, 4, -9, 6]
        for (i, shape) in shapes.enumerated() {
            let n = SKSpriteNode(texture: FishArt.silhouette(shape, color: 0x6FA3D0))
            n.anchorPoint = CGPoint(x: 0.5, y: 0)
            n.zPosition = 1
            addChild(n)
            shadows.append((n, speeds[i], CGFloat(i % 3)))
        }
        for _ in 0..<9 {
            let s = SKSpriteNode(color: NSColor(hex: 0xDDE6FF), size: CGSize(width: 1, height: 1))
            s.zPosition = 0.5
            addChild(s)
            stars.append(s)
        }
        for _ in 0..<3 {
            let f = SKSpriteNode(texture: FishArt.glow(0xC8FF7A, size: 16))
            f.size = CGSize(width: 6, height: 6)
            f.blendMode = .add
            f.zPosition = 9
            addChild(f)
            fireflies.append(f)
        }

        for n in [dock, dockEdge, postL, postR] { n.anchorPoint = .zero; n.zPosition = 4; addChild(n) }
        lanternGlow.blendMode = .add
        lanternGlow.zPosition = 4.5
        lanternGlow.alpha = 0.35
        addChild(lanternGlow)
        lantern.zPosition = 5
        addChild(lantern)

        fisher.anchorPoint = CGPoint(x: 0.5, y: 0)
        fisher.zPosition = 6
        addChild(fisher)
        jumper.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        jumper.zPosition = 2.8
        jumper.alpha = 0.55
        jumper.isHidden = true
        addChild(jumper)
        rod.strokeColor = NSColor(hex: 0xB88B5A)
        rod.lineWidth = 1
        line.strokeColor = NSColor(white: 0.92, alpha: 0.5)
        line.lineWidth = 0.5
        for n in [rod, line] {
            n.isAntialiased = true
            n.zPosition = 7
            addChild(n)
        }
        bobberGlow.blendMode = .add
        bobberGlow.alpha = 0
        bobberGlow.zPosition = 7.5
        addChild(bobberGlow)
        bobber.zPosition = 8
        addChild(bobber)
        hooked.zPosition = 2
        hooked.alpha = 0
        addChild(hooked)

        luckyBand.blendMode = .add
        luckyBand.alpha = 0
        luckyBand.zPosition = 2.5
        addChild(luckyBand)

        for _ in 0..<4 {
            let r = SKShapeNode(ellipseOf: CGSize(width: 12, height: 3))
            r.strokeColor = NSColor(hex: 0xBFE3FF, alpha: 0.55)
            r.lineWidth = 0.5
            r.fillColor = .clear
            r.alpha = 0
            r.zPosition = 3.5
            addChild(r)
            ripples.append(r)
        }

        flyer.zPosition = 20
        flyer.isHidden = true
        addChild(flyer)
        slotGlow.blendMode = .add
        slotGlow.alpha = 0
        slotGlow.zPosition = 9
        addChild(slotGlow)
        slot.zPosition = 10
        addChild(slot)
        coin.zPosition = 10
        addChild(coin)
        goldLabel.fontSize = 9
        goldLabel.fontColor = NSColor(hex: 0xF3D58A)
        goldLabel.horizontalAlignmentMode = .right
        goldLabel.verticalAlignmentMode = .center
        goldLabel.zPosition = 10
        addChild(goldLabel)

        for _ in 0..<56 {
            let p = SKSpriteNode(color: .white, size: CGSize(width: 1, height: 1))
            p.isHidden = true
            p.zPosition = 19
            addChild(p)
            particlePool.append(p)
        }

        dim.anchorPoint = .zero
        dim.alpha = 0.55
        dim.zPosition = 50
        dim.isHidden = true
        addChild(dim)
        dimLabel.fontSize = 8
        dimLabel.fontColor = NSColor(white: 0.75, alpha: 1)
        dimLabel.verticalAlignmentMode = .center
        dimLabel.zPosition = 51
        dimLabel.isHidden = true
        addChild(dimLabel)

        fx = MusicFX(parent: self)
        critter = Critter(parent: self)
        world = WorldFX(parent: self)
    }

    private func layout() {
        let W = size.width, H = size.height
        guard W > 0, H > 0 else { return }
        px = H >= 28 ? 2 : 1
        waterY = H >= 28 ? 9 : max(6, (H * 0.3).rounded())
        leftEnd = notchRange?.lowerBound ?? W * 0.36
        rightStart = notchRange?.upperBound ?? W * 0.64

        water.size = CGSize(width: W, height: waterY)
        waterline.size = CGSize(width: W, height: 1)
        waterline.position = CGPoint(x: 0, y: waterY - 1)
        for (i, g) in glints.enumerated() {
            g.position = CGPoint(x: CGFloat(i) * W / CGFloat(glints.count) + CGFloat((i * 53) % 13),
                                 y: waterY - 2 - CGFloat(i % 3) * 2)
        }
        for (i, s) in shadows.enumerated() {
            if let t = s.node.texture {
                let scale = px * (0.55 + 0.1 * s.depth)
                s.node.size = CGSize(width: t.size().width * scale, height: t.size().height * scale)
            }
            s.node.position = CGPoint(x: CGFloat(i) * W / CGFloat(shadows.count) + 15, y: 1 + s.depth * 1.5)
            s.node.xScale = s.speed < 0 ? -1 : 1
        }

        // Left wing: dock + fisher; the bobber sits near the notch edge.
        let dockX = inset
        dockTop = waterY + 2
        // Fisher canvas scale: half-point steps (whole device pixels on Retina) so the head never clips.
        let canvas = SkinArt.canvas
        fpx = max(1, min(2, floor((H - dockTop) / canvas.height * 2) / 2))
        let dockW: CGFloat = max(30, (canvas.width * fpx + 10).rounded())
        dock.size = CGSize(width: dockW, height: 1)
        dock.position = CGPoint(x: dockX, y: waterY)
        dockEdge.size = CGSize(width: dockW, height: 1)
        dockEdge.position = CGPoint(x: dockX, y: waterY + 1)
        postL.size = CGSize(width: 2, height: waterY)
        postL.position = CGPoint(x: dockX + 2, y: 0)
        postR.size = CGSize(width: 2, height: waterY)
        postR.position = CGPoint(x: dockX + dockW - 4, y: 0)
        lantern.position = CGPoint(x: dockX + 3, y: waterY + 7)
        lanternGlow.size = CGSize(width: 22, height: 22)

        let fisherLeft = dockX + 4
        fisherCenterX = (fisherLeft + canvas.width * fpx / 2).rounded()
        if let a = art {
            // AI art: 64px → 32pt at native Retina resolution; the painted dock replaces ours. Lift the sprite
            // off the strip bottom only as far as the tallest frame's head still fits (never clips).
            let pxH = a.idle[0].pixels.height, pxW = a.idle[0].pixels.width
            artScale = H >= pxH / 2 ? 0.5 : floor(H / pxH * 4) / 4
            let top = a.all.map { $0.content.maxY }.max() ?? pxH
            dockTop = max(0, min(1, ((H - top * artScale) * 2).rounded(.down) / 2))
            let left = ((dockX - 2 - a.idle[0].content.minX * artScale) * 2).rounded() / 2
            fisherCenterX = left + pxW * artScale / 2
        }
        for n in [dock, dockEdge, postL, postR] { n.isHidden = art != nil }
        rod.isHidden = art != nil
        fisherX = fisherCenterX
        sizeFisher()
        fisher.position = CGPoint(x: fisherCenterX, y: dockTop)
        let rh = skin.rodHand
        hand = CGPoint(x: fisherCenterX - canvas.width * fpx / 2 + (rh.x + 0.5) * fpx,
                       y: dockTop + (rh.y + 0.5) * fpx)
        let reach = min(44, max(18, (leftEnd - hand.x) * 0.42))
        rodTipRest = CGPoint(x: hand.x + reach, y: max(hand.y + 3, H - 3))
        if let a = art {
            rodTipRest = artTipPoint(a.idle[0], yScale: 1)
            artTip = rodTipRest
            lantern.position = CGPoint(x: fisherBox.minX + 1, y: waterY + 7)
        }
        bobberRest = CGPoint(x: max(rodTipRest.x + 12, leftEnd - 14), y: waterY - 1)
        bobber.size = CGSize(width: 3 * px * 0.75, height: 4 * px * 0.75)
        bobberGlow.size = CGSize(width: 22, height: 22)

        luckyBand.size = CGSize(width: max(W, 200) * 1.1, height: waterY * 2.6)
        luckyBand.position = CGPoint(x: W / 2, y: waterY - 1)

        // Right wing: last catch slot + gold, aligned to the outer edge.
        if goldLabel.text == nil { goldLabel.text = Self.format(game.gold) }
        layoutHUD()

        // Stars live in the empty sky of both wings.
        for (i, s) in stars.enumerated() {
            let lo1 = rodTipRest.x + 6, hi1 = max(lo1 + 1, leftEnd - 4)
            let lo2 = rightStart + 6, hi2 = max(lo2 + 1, slotCenter.x - 22)
            let x = i % 2 == 0 ? CGFloat.random(in: lo1...hi1) : CGFloat.random(in: lo2...hi2)
            s.position = CGPoint(x: x.rounded(), y: CGFloat.random(in: (waterY + 5)...max(waterY + 6, H - 3)).rounded())
        }

        dim.size = CGSize(width: W, height: H)
        dimLabel.horizontalAlignmentMode = .left
        dimLabel.position = CGPoint(x: fisherBox.maxX + 3, y: H - 7)
        fx.layout(size: size, waterY: waterY, leftEdge: inset, rightStart: rightStart, slotX: slotCenter.x)
        world.layout(size: size, waterY: waterY, leftEnd: leftEnd, rightStart: rightStart, fisherBox: fisherBox, bobber: bobberRest)
        jumper.size = CGSize(width: 8 * px * 0.6, height: 4 * px * 0.6)
        if castT >= 1 { bobberPos = bobberRest }
        lanternGlow.position = lantern.position
        applyTimeOfDay(force: true)
    }

    private func layoutHUD() {
        let W = size.width, H = size.height
        let midY = ((waterY + H) / 2).rounded() + 0.5
        goldLabel.position = CGPoint(x: W - inset - 2, y: midY)
        let textW = goldLabel.frame.width / max(0.01, goldLabel.xScale)
        coin.size = CGSize(width: 4 * px * 0.75, height: 4 * px * 0.75)
        coin.position = CGPoint(x: (W - inset - 2 - textW - 5).rounded(), y: midY)
        slotCenter = CGPoint(x: (coin.position.x - 17).rounded(), y: midY)
        slot.position = slotCenter
        slotGlow.position = slotCenter
        slotGlow.size = CGSize(width: 26, height: 26)
    }

    // MARK: Events

    private func handle(_ e: GameEvent) {
        switch e {
        case .bigCatch(let r):
            // The notch does the big celebration; the strip adds a little cheer over the fisher.
            let c = CGPoint(x: fisherBox.midX, y: min(size.height - 3, fisherBox.maxY - 2))
            burst(at: c, color: r.species.rarity.nsColor, count: 12, speed: 18)
            burst(at: c, color: NSColor(hex: 0xFFE08A), count: 8, speed: 12)
            if art != nil { artHopT = 0 }
        case .worldEventStarted(let e):
            world.start(e)
            CharacterAudio.shared.playEvent(e, tapped: nil)
        case .worldEventEnded(let e, let tapped):
            world.end(e, tapped: tapped)
            CharacterAudio.shared.playEvent(e, tapped: tapped)
        case .skinChanged(let id):
            applySkin(id, animated: true)
        case .cast:
            castT = 0
            slack = 3
            Sound.shared.play(.cast)
        case .bite(let s):
            critter.scare()
            hooked.texture = FishArt.silhouette(s.shape, color: 0x06111D)
            if let t = hooked.texture { hooked.size = CGSize(width: t.size().width * px * 0.7, height: t.size().height * px * 0.7) }
            ripple(at: bobberRest, big: true)
            splash(at: bobberRest, count: 4, color: NSColor(hex: 0xBFE3FF))
        case .luckyStarted(let s):
            hooked.texture = FishArt.silhouette(s.shape, color: 0xD9A441)
            Sound.shared.play(.luckyStart)
        case .luckyClaimed:
            burst(at: CGPoint(x: bobberPos.x, y: waterY + 2), color: NSColor(hex: 0xFFD166), count: 22, speed: 26)
            floatText("×2", at: CGPoint(x: bobberPos.x, y: waterY + 7), color: NSColor(hex: 0xFFE08A), size: 9)
            Sound.shared.play(.luckyClaim)
            CharacterAudio.shared.play(.luckyClaim, skin: skinID)
            Haptics.tap(.levelChange)
        case .caught(let r):
            startFlight(r)
            Sound.shared.play(.catchChime(r.species.rarity))
        case .missed:
            hop = (0, bobberRest)
            slack = 7
            Sound.shared.play(.miss)
        case .upgraded:
            Sound.shared.play(.coin)
        }
    }

    // MARK: Frame loop

    override func update(_ currentTime: TimeInterval) {
        let dt = lastUpdate == 0 ? 1.0 / 30 : min(0.1, currentTime - lastUpdate)
        lastUpdate = currentTime
        time += dt

        nightCheck -= dt
        if nightCheck <= 0 { nightCheck = 30; applyTimeOfDay(force: false) }
        music = MusicSnap.read()

        animateAmbient(CGFloat(dt))
        updateGold(dt)

        let kind = game.phaseKind
        if kind != lastKind {
            if kind == .result {
                reelFrom = bobberPos
                reelT = 0
            }
            lastKind = kind
        }

        var tipOffset = CGVector.zero
        var pulling = false
        var lucky = false

        if castT < 1 {
            castT = min(1, castT + dt / 0.55)
            let k = CGFloat(easeOut(castT))
            let from = CGPoint(x: rodTipRest.x, y: rodTipRest.y - 5)
            let peak = max(from.y, size.height - 2)
            bobberPos = CGPoint(x: from.x + (bobberRest.x - from.x) * k, y: quad(from.y, peak, bobberRest.y, k))
            if castT >= 1 {
                ripple(at: bobberRest, big: false)
                splash(at: bobberRest, count: 3, color: NSColor(hex: 0xBFE3FF))
                Sound.shared.play(.plop)
            }
        } else {
            switch game.phase {
            case .waiting:
                let bounce = CGFloat(music.pulse * fx.lofiMix) * 1.3
                bobberPos = CGPoint(x: bobberRest.x + CGFloat(sin(time * 0.6)) * 0.4,
                                    y: bobberRest.y + CGFloat(sin(time * 2.1)) * 0.7 + bounce)
                tipOffset = CGVector(dx: CGFloat(sin(time * 0.9)) * 1.0,
                                     dy: CGFloat(sin(time * 1.3 + 1)) * 0.7 - bounce * 0.6)
                let slackTarget = 3 + CGFloat(sin(time * 0.7)) * 0.9
                slack += (slackTarget - slack) * CGFloat(min(1, dt * 3))
                rippleAcc += dt
                if rippleAcc > 6 { rippleAcc = Double.random(in: 0...2); ripple(at: bobberRest, big: false) }
            case .hooking(_, let remaining, let total):
                let p = 1 - remaining / total
                pulling = true
                bobberPos = CGPoint(x: bobberRest.x + CGFloat(sin(time * 19)) * 0.8,
                                    y: bobberRest.y - 2 - CGFloat(abs(sin(time * 9))) * 1.5)
                tipOffset = CGVector(dx: -2, dy: -3 - CGFloat(p) * 2 + CGFloat(sin(time * 15)) * 0.8)
                slack += (0 - slack) * CGFloat(min(1, dt * 8))
                showHooked(gold: false)
            case .lucky(_, let remaining, _):
                lucky = true
                pulling = true
                let breath = CGFloat(0.5 + 0.5 * sin(time * 2.6))
                bobberPos = CGPoint(x: bobberRest.x + CGFloat(sin(time * 7)) * 0.6, y: bobberRest.y - 1.5 - breath)
                tipOffset = CGVector(dx: -1, dy: -2 - breath * 1.5)
                slack += (0.5 - slack) * CGFloat(min(1, dt * 6))
                showHooked(gold: true)
                let fadeOut = CGFloat(min(1, remaining / 1.5))
                luckyBand.alpha = (0.18 + 0.22 * breath) * fadeOut
                bobberGlow.alpha = (0.45 + 0.45 * breath) * fadeOut
                moteAcc += dt
                if moteAcc > 0.22 {
                    moteAcc = 0
                    emit(at: CGPoint(x: bobberRest.x + CGFloat.random(in: -16...16), y: waterY - CGFloat.random(in: 0...3)),
                         v: CGVector(dx: CGFloat.random(in: -2...2), dy: CGFloat.random(in: 5...9)),
                         color: NSColor(hex: 0xFFD98A), life: 1.4, gravity: 0)
                }
            case .result:
                if reelT < 1 { reelT = min(1, reelT + dt / 0.6) }
                let hang = CGPoint(x: rodTipRest.x, y: rodTipRest.y - 6 + CGFloat(sin(time * 3)) * 0.6)
                let k = CGFloat(easeInOut(reelT))
                bobberPos = CGPoint(x: reelFrom.x + (hang.x - reelFrom.x) * k, y: reelFrom.y + (hang.y - reelFrom.y) * k)
                slack += (1 - slack) * CGFloat(min(1, dt * 4))
            }
        }
        if !lucky {
            luckyBand.alpha *= 0.9
            bobberGlow.alpha *= 0.85
        }
        if game.phaseKind != .hooking && game.phaseKind != .lucky { hooked.alpha *= 0.8 }

        updateFisher(dt, pulling: pulling || flight != nil)
        bobber.position = bobberPos
        bobberGlow.position = bobberPos
        let tip: CGPoint
        if art != nil {
            tip = artTip   // the painted rod doesn't bend: the line must stay glued to its tip
        } else {
            tip = CGPoint(x: rodTipRest.x + tipOffset.dx, y: rodTipRest.y + tipOffset.dy)
            drawRod(tip: tip, bend: -tipOffset.dy)
        }
        drawLine(from: tip, to: CGPoint(x: bobberPos.x, y: bobberPos.y + 2))

        let calm = game.phaseKind == .waiting && castT >= 1 && flight == nil && hop == nil && !game.isPaused
        critter.update(dt: dt, time: time, tip: tip, night: lastNight ?? false, canLand: calm, sceneSize: size)
        let box = fisherBox
        let head = CGPoint(x: box.minX + box.width * 0.9, y: min(size.height - 6, box.maxY - 7))
        fx.update(dt: dt, time: time, music: music, head: head)
        if let e = game.activeEvent, world.event != e { world.start(e) }   // e.g. scene rebuilt mid-event
        world.update(dt: dt, time: time, remaining: game.eventRemaining)
        updateJump(dt, calm: calm)

        updateHop(dt)
        updateFlight(dt)
        updateParticles(dt)
        updatePause()
        tuneFrameRate()
    }

    // MARK: Ambient

    private func animateAmbient(_ dt: CGFloat) {
        let W = size.width
        for (i, g) in glints.enumerated() {
            g.position.x -= 2.5 * dt
            if g.position.x < -3 { g.position.x += W + 6 }
            let a = max(0, sin(time * 0.8 + Double(i) * 1.9))
            g.alpha = CGFloat(0.06 + 0.4 * a * a + 0.35 * music.pulse * fx.lofiMix)
        }
        for s in shadows {
            s.node.position.x += s.speed * dt
            if s.node.position.x > W + 20 { s.node.position.x = -20 }
            if s.node.position.x < -20 { s.node.position.x = W + 20 }
            s.node.position.y = 1 + s.depth * 1.5 + CGFloat(sin(time * 0.7 + Double(s.depth))) * 0.5
        }
        for (i, s) in stars.enumerated() where !s.isHidden {
            s.alpha = CGFloat(0.25 + 0.55 * max(0, sin(time * (0.6 + Double(i) * 0.13) + Double(i))))
        }
        waterline.alpha = waterlineBase + CGFloat(0.25 * music.pulse * fx.lofiMix)
        let night = lastNight ?? false
        let pond = fx.pondMix
        for (i, f) in fireflies.enumerated() {
            let visible = night || pond > 0.01
            if f.isHidden == visible { f.isHidden = !visible }
            guard visible else { continue }
            let t = time * (0.35 + Double(i) * 0.07) + Double(i) * 2.1
            f.position = CGPoint(x: inset + 44 + CGFloat(i) * 16 + CGFloat(sin(t)) * 10,
                                 y: waterY + 5 + CGFloat(sin(t * 1.7)) * 3 + CGFloat(i))
            let free = night ? 0.15 + 0.55 * max(0, sin(t * 2.3)) : 0
            let synced = 0.1 + 0.85 * fx.fireflySync(i, beat: music.beat)
            f.alpha = CGFloat(free * (1 - pond) + synced * pond)
        }
        if !lanternGlow.isHidden {
            lanternGlow.alpha = 0.28 + 0.06 * CGFloat(sin(time * 3.1)) + 0.03 * CGFloat(sin(time * 7.3))
        }
    }

    private func applyTimeOfDay(force: Bool) {
        let night = game.isNight
        guard force || night != lastNight else { return }
        lastNight = night
        water.texture = night ? FishArt.vGradient(top: 0x123153, bottom: 0x040A14)
                              : FishArt.vGradient(top: 0x2A6E9E, bottom: 0x0A2238)
        waterline.color = night ? NSColor(hex: 0x6FA3D0) : NSColor(hex: 0xA6D8FF)
        waterlineBase = night ? 0.55 : 0.7
        waterline.alpha = waterlineBase
        for s in stars { s.isHidden = !night }
        lantern.isHidden = !night
        lanternGlow.isHidden = !night
        for s in shadows { s.node.alpha = night ? 0.16 : 0.22 }
        for g in glints { g.color = night ? NSColor(hex: 0xBFD8FF) : NSColor(hex: 0xFFF4D6) }
    }

    private func showHooked(gold: Bool) {
        hooked.alpha += (0.7 - hooked.alpha) * 0.2
        hooked.position = CGPoint(x: bobberRest.x + 3 + CGFloat(sin(time * 11)) * 1.5, y: 1.5)
        hooked.xScale = sin(time * 5) > 0 ? 1 : -1
        if gold { hooked.alpha = 0.35 + 0.3 * CGFloat(0.5 + 0.5 * sin(time * 2.6)) }
    }

    // MARK: Rod & line

    // Rebuilding an SKShapeNode path re-tessellates it; skip when nothing moved visibly (< 0.1pt).
    private var lastRodKey = SIMD4<Float>(repeating: .nan)
    private var lastLineKey = SIMD4<Float>(repeating: .nan)
    private var lastLineSlack: CGFloat = .nan
    private var lastRodBend: CGFloat = .nan
    private static func quant(_ a: CGPoint, _ b: CGPoint) -> SIMD4<Float> {
        SIMD4(Float((a.x * 10).rounded()), Float((a.y * 10).rounded()), Float((b.x * 10).rounded()), Float((b.y * 10).rounded()))
    }

    private func drawRod(tip: CGPoint, bend: CGFloat) {
        let key = Self.quant(tip, hand)
        let b = (bend * 10).rounded()
        if key == lastRodKey && b == lastRodBend { return }
        lastRodKey = key; lastRodBend = b
        let p = CGMutablePath()
        p.move(to: hand)
        let ctrl = CGPoint(x: (hand.x + tip.x) / 2, y: (hand.y + tip.y) / 2 + 2 + bend * 0.6)
        p.addQuadCurve(to: tip, control: ctrl)
        rod.path = p
    }

    private func drawLine(from tip: CGPoint, to end: CGPoint) {
        let key = Self.quant(tip, end)
        let sl = (slack * 10).rounded()
        if key == lastLineKey && sl == lastLineSlack { return }
        lastLineKey = key; lastLineSlack = sl
        let p = CGMutablePath()
        p.move(to: tip)
        let ctrl = CGPoint(x: (tip.x + end.x) / 2, y: min(tip.y, end.y) - slack)
        p.addQuadCurve(to: end, control: ctrl)
        line.path = p
    }

    // MARK: Catch flight

    private func startFlight(_ r: CatchResult) {
        let s = r.species
        flyer.texture = FishArt.texture(for: s)
        if let t = flyer.texture { flyer.size = CGSize(width: t.size().width * px * 0.85, height: t.size().height * px * 0.85) }
        flyer.isHidden = false
        flyer.setScale(1)
        flyer.alpha = 1
        flyer.zRotation = 0
        let from = CGPoint(x: bobberRest.x, y: waterY - 2)
        let to = slotCenter
        let ctrl = CGPoint(x: (from.x + to.x) / 2, y: size.height + 14)
        flight = (0, 1.25, from, ctrl, to, r, 0)
        pendingGold = r.gold
        hooked.alpha = 0
        splash(at: from, count: 7, color: NSColor(hex: 0xBFE3FF))
        ripple(at: bobberRest, big: true)
    }

    private func updateFlight(_ dt: Double) {
        guard var f = flight else { return }
        f.t = min(1, f.t + dt / f.dur)
        let k = CGFloat(easeInOut(f.t))
        let a = f.from, c = f.ctrl, b = f.to
        func at(_ k: CGFloat) -> CGPoint {
            let u = 1 - k
            return CGPoint(x: u * u * a.x + 2 * u * k * c.x + k * k * b.x,
                           y: u * u * a.y + 2 * u * k * c.y + k * k * b.y)
        }
        let pos = at(k)
        let ahead = at(min(1, k + 0.02))
        flyer.position = pos
        flyer.zRotation = max(-0.5, min(0.5, atan2(ahead.y - pos.y, max(0.01, ahead.x - pos.x)) * 0.6))
        flyer.setScale(1 - 0.35 * k)

        f.trailAcc += dt
        let color = f.result.species.rarity.nsColor
        while f.trailAcc > 0.025 {
            f.trailAcc -= 0.025
            emit(at: CGPoint(x: pos.x - 3, y: pos.y + CGFloat.random(in: -1...1)),
                 v: CGVector(dx: CGFloat.random(in: -3...0), dy: CGFloat.random(in: -2...2)),
                 color: color, life: 0.45, gravity: 0)
        }
        if f.t >= 1 {
            flight = nil
            flyer.isHidden = true
            flyer.zRotation = 0
            land(f.result)
        } else {
            flight = f
        }
    }

    private func land(_ r: CatchResult) {
        pendingGold = 0
        setSlot(r.species, animated: true)
        floatText("+\(Self.format(r.gold))", at: CGPoint(x: goldLabel.position.x - goldLabel.frame.width / 2, y: waterY + 3),
                  color: NSColor(hex: 0xF3D58A), size: 6, rise: 2)
        goldLabel.removeAction(forKey: "pulse")
        goldLabel.run(.sequence([.scale(to: 1.12, duration: 0.08), .scale(to: 1, duration: 0.25)]), withKey: "pulse")
        if r.isNew {
            floatText("new", at: CGPoint(x: slot.frame.minX - 9, y: slotCenter.y), color: NSColor(hex: 0x9EF0C0), size: 6,
                      hold: 2.5, rise: 0)
        }
        if r.species.rarity >= .epic {
            burst(at: slotCenter, color: r.species.rarity.nsColor, count: 14, speed: 18)
        }
        slotGlow.color = r.species.rarity.nsColor
        slotGlow.colorBlendFactor = 1
        slotGlow.removeAllActions()
        slotGlow.alpha = r.species.rarity >= .rare ? 0.7 : 0.35
        slotGlow.run(.fadeAlpha(to: r.species.rarity >= .epic ? 0.25 : 0, duration: 1.6))
    }

    private func setSlot(_ s: Species, animated: Bool) {
        slot.texture = FishArt.texture(for: s)
        if let t = slot.texture {
            let maxW: CGFloat = 22, maxH = max(6, size.height - waterY - 6)
            let scale = min(px * 0.8, maxW / t.size().width, maxH / t.size().height)
            slot.size = CGSize(width: t.size().width * scale, height: t.size().height * scale)
        }
        if animated {
            slot.removeAllActions()
            slot.setScale(1.35)
            slot.run(.scale(to: 1, duration: 0.25))
        }
    }

    private func updateGold(_ dt: Double) {
        let target = Double(game.gold - pendingGold)
        if displayedGold < 0 { displayedGold = target }
        guard displayedGold != target else { return }
        displayedGold += (target - displayedGold) * min(1, dt * 6)
        if abs(target - displayedGold) < 0.5 { displayedGold = target }
        let text = Self.format(Int(displayedGold.rounded()))
        if goldLabel.text != text { goldLabel.text = text; layoutHUD() }
    }

    /// Compact, locale-independent: 987 · 9876 · 12.3k · 456k · 1.2m
    static func format(_ n: Int) -> String {
        if n >= 1_000_000 { return String(format: "%.1fm", Double(n) / 1_000_000) }
        if n >= 100_000 { return "\(n / 1000)k" }
        if n >= 10_000 { return String(format: "%.1fk", Double(n) / 1000) }
        return "\(n)"
    }

    // MARK: Miss hop

    private func updateHop(_ dt: Double) {
        guard var h = hop else { return }
        if h.t == 0 {
            flyer.texture = hooked.texture
            if let t = flyer.texture { flyer.size = CGSize(width: t.size().width * px * 0.7, height: t.size().height * px * 0.7) }
            flyer.isHidden = false
            flyer.alpha = 0.85
            flyer.setScale(1)
            hooked.alpha = 0
        }
        h.t = min(1, h.t + dt / 0.55)
        let k = CGFloat(h.t)
        flyer.position = CGPoint(x: h.from.x + 6 + 8 * k, y: waterY - 3 + 9 * sin(.pi * k))
        flyer.zRotation = -k * 3
        if h.t >= 1 {
            hop = nil
            flyer.isHidden = true
            flyer.zRotation = 0
            let p = CGPoint(x: h.from.x + 14, y: waterY - 1)
            splash(at: p, count: 6, color: NSColor(hex: 0xBFE3FF))
            ripple(at: p, big: true)
            floatText("slipped away", at: CGPoint(x: inset + 30 + 26, y: waterY + 4),
                      color: NSColor(white: 0.62, alpha: 0.75), size: 6, hold: 0.8, rise: 1)
        } else {
            hop = h
        }
    }

    // MARK: Particles & effects

    private func emit(at p: CGPoint, v: CGVector, color: NSColor, life: Double, gravity: CGFloat) {
        guard let node = particlePool.popLast() else { return }
        node.isHidden = false
        node.color = color
        node.alpha = 1
        node.position = p
        live.append(Particle(node: node, v: v, life: life, maxLife: life, gravity: gravity))
    }

    private func updateParticles(_ dt: Double) {
        guard !live.isEmpty else { return }
        var i = 0
        while i < live.count {
            live[i].life -= dt
            if live[i].life <= 0 {
                live[i].node.isHidden = true
                particlePool.append(live[i].node)
                live.swapAt(i, live.count - 1)
                live.removeLast()
                continue
            }
            live[i].v.dy -= live[i].gravity * CGFloat(dt)
            live[i].node.position.x += live[i].v.dx * CGFloat(dt)
            live[i].node.position.y += live[i].v.dy * CGFloat(dt)
            live[i].node.alpha = CGFloat(live[i].life / live[i].maxLife)
            i += 1
        }
    }

    private func burst(at p: CGPoint, color: NSColor, count: Int, speed: CGFloat) {
        for i in 0..<count {
            let a = CGFloat(i) / CGFloat(count) * .pi * 2 + CGFloat.random(in: -0.3...0.3)
            let v = speed * CGFloat.random(in: 0.5...1.1)
            emit(at: p, v: CGVector(dx: cos(a) * v, dy: sin(a) * v * 0.6), color: i % 3 == 0 ? .white : color,
                 life: Double.random(in: 0.5...0.9), gravity: 8)
        }
    }

    private func splash(at p: CGPoint, count: Int, color: NSColor) {
        for _ in 0..<count {
            emit(at: p, v: CGVector(dx: CGFloat.random(in: -10...10), dy: CGFloat.random(in: 8...16)),
                 color: color, life: 0.45, gravity: 50)
        }
    }

    private func ripple(at p: CGPoint, big: Bool) {
        let r = ripples[nextRipple]
        nextRipple = (nextRipple + 1) % ripples.count
        r.removeAllActions()
        r.position = CGPoint(x: p.x, y: waterY - 1)
        r.setScale(0.3)
        r.alpha = big ? 0.8 : 0.5
        r.run(.group([.scale(to: big ? 2.0 : 1.4, duration: big ? 1.0 : 0.8),
                      .fadeOut(withDuration: big ? 1.0 : 0.8)]))
    }

    private func floatText(_ text: String, at p: CGPoint, color: NSColor, size: CGFloat, hold: Double = 0.5, rise: CGFloat = 3) {
        let l = SKLabelNode(fontNamed: "Menlo-Bold")
        l.text = text
        l.fontSize = size
        l.fontColor = color
        l.verticalAlignmentMode = .center
        l.position = p
        l.zPosition = 30
        l.alpha = 0
        addChild(l)
        l.run(.sequence([
            .group([.fadeIn(withDuration: 0.15), .moveBy(x: 0, y: rise, duration: 0.3)]),
            .wait(forDuration: hold),
            .group([.fadeOut(withDuration: 0.5), .moveBy(x: 0, y: rise, duration: 0.5)]),
            .removeFromParent(),
        ]))
    }

    // MARK: Pause & frame rate

    private func updatePause() {
        let paused = game.isPaused
        guard paused != lastPaused else { return }
        lastPaused = paused
        dim.isHidden = !paused
        dimLabel.isHidden = !paused
        dimLabel.text = game.cameraPaused ? "on a call" : "zz"
    }

    /// Fast motion (cast, catch arc) renders at 60fps; bites/particles at 30; music/critter/fidget
    /// motion at 15; quiet water idles at 12fps — the strip is tiny pixel art, so this is invisible
    /// but keeps the always-on app near ~1–2% CPU.
    private func tuneFrameRate() {
        // Only real fast motion gets 60fps. Lingering particles (lucky motes, sparkles) are slow
        // drifters: 30fps is plenty — otherwise a 12s Lucky Bite would pin the strip at 60fps.
        let busy = castT < 1 || flight != nil || hop != nil
        let biting = game.phaseKind == .hooking || game.phaseKind == .lucky || !live.isEmpty || world.isBusy
        let lively = fx.rainMix > 0.05 || fx.lofiMix > 0.05 || critter.isFlying || jump != nil
            || shakeT < 1 || fidget != nil || artHopT < 1 || world.isLively
        let fps = busy ? 60 : (biting ? 30 : (lively ? 15 : 12))
        if fps != lastFPS, let v = view {
            lastFPS = fps
            v.preferredFramesPerSecond = fps
        }
    }

    // MARK: Fisher skin & idle life

    private func applySkin(_ id: String, animated: Bool) {
        let resolved = Skins.byID[id] != nil ? id : Skins.defaultID
        skinID = resolved
        skin = SkinArt.frames(resolved)
        gridFidgets = skin.fidgets.filter { !$0.isEmpty }
        art = Assets.hasArt(resolved) ? ArtSkin.frames(resolved) : nil
        artFrame = art?.idle.first
        artIdle = 0
        artHopT = 1
        breathIndex = 0
        fidget = nil
        fisher.texture = artFrame?.texture ?? skin.idle.first ?? skin.blink
        fisher.yScale = 1
        if built { layout() } else { sizeFisher() }
        guard animated else { return }
        let c = CGPoint(x: fisherBox.midX, y: fisherBox.minY + fisherBox.height * 0.45)
        burst(at: c, color: NSColor(white: 0.85, alpha: 1), count: 18, speed: 16)
        burst(at: c, color: NSColor(hex: 0xFFE08A), count: 8, speed: 24)
        fisher.removeAction(forKey: "swap")
        fisher.setScale(0.5)
        fisher.run(.sequence([.scale(to: 1.12, duration: 0.14), .scale(to: 1, duration: 0.12)]), withKey: "swap")
        Sound.shared.play(.click)
    }

    /// Visible fisher bounds in scene points (art: opaque content; grid: the 14×14 canvas).
    private var fisherBox: CGRect {
        if let a = art, let f = a.idle.first {
            let c = f.content
            return CGRect(x: fisherCenterX + (c.minX - f.pixels.width / 2) * artScale, y: dockTop + c.minY * artScale,
                          width: c.width * artScale, height: c.height * artScale)
        }
        let c = SkinArt.canvas
        return CGRect(x: fisherCenterX - c.width * fpx / 2, y: dockTop, width: c.width * fpx, height: c.height * fpx)
    }

    private func artTipPoint(_ f: ArtFrame, yScale: CGFloat) -> CGPoint {
        CGPoint(x: fisherCenterX + (f.tip.x - f.pixels.width / 2) * artScale,
                y: fisher.position.y + f.tip.y * artScale * yScale)
    }

    private func sizeFisher() {
        if let f = artFrame {
            let target = CGSize(width: f.pixels.width * artScale, height: f.pixels.height * artScale)
            if fisher.size != target { fisher.size = target }
            return
        }
        guard let t = fisher.texture else { return }
        let s = t.size()
        let target = CGSize(width: s.width * fpx, height: s.height * fpx)
        if fisher.size != target { fisher.size = target }
    }

    /// Breathing, blinks, fidgets, beat nods and the occasional rain shake.
    private func updateFisher(_ dt: Double, pulling: Bool) {
        let calm = !pulling && castT >= 1 && game.phaseKind == .waiting && !game.isPaused
        if let a = art { updateArtFisher(dt, pulling: pulling, calm: calm, a); return }

        breathAcc += dt
        if breathAcc >= 0.8 { breathAcc = 0; breathIndex = (breathIndex + 1) % max(1, skin.idle.count) }

        if blinkHold > 0 { blinkHold -= dt } else {
            blinkIn -= dt
            if blinkIn <= 0 { blinkHold = 0.13; blinkIn = Double.random(in: 2...6) }
        }

        if !calm { fidget = nil }
        if var f = fidget {
            f.acc += dt
            if f.acc >= 0.16 { f.acc = 0; f.i += 1 }
            fidget = f.i < f.frames.count ? f : nil
        } else if calm, let pick = gridFidgets.randomElement() {
            fidgetIn -= dt
            if fidgetIn <= 0 {
                fidgetIn = fx.lofiMix > 0.5 ? Double.random(in: 12...28) : Double.random(in: 8...20)
                fidget = (pick, 0, 0)
                CharacterAudio.shared.play(.fidget, skin: skinID)
            }
        }

        if calm && fx.rainMix > 0.5 && fidget == nil {
            shakeIn -= dt
            if shakeIn <= 0 {
                shakeIn = Double.random(in: 20...40)
                shakeT = 0
                let top = CGPoint(x: fisherCenterX, y: dockTop + SkinArt.canvas.height * fpx - 4)
                for _ in 0..<6 {
                    emit(at: CGPoint(x: top.x + CGFloat.random(in: -5...5), y: top.y),
                         v: CGVector(dx: CGFloat.random(in: -14...14), dy: CGFloat.random(in: 4...12)),
                         color: NSColor(hex: 0xB9D6F2), life: 0.5, gravity: 40)
                }
            }
        }
        if shakeT < 1 { shakeT = min(1, shakeT + dt / 0.45) }

        let nodding = !pulling && fidget == nil && fx.lofiMix > 0.3 && music.playing
            && music.phase < 0.2 && music.pulse > 0.2
        let tex: SKTexture
        if pulling { tex = skin.pull }
        else if let f = fidget { tex = f.frames[f.i] }
        else if nodding { tex = skin.nod }
        else if blinkHold > 0 { tex = skin.blink }
        else if skin.idle.isEmpty { tex = skin.blink }
        else { tex = skin.idle[breathIndex % skin.idle.count] }
        if fisher.texture !== tex { fisher.texture = tex; sizeFisher() }

        let shakeX: CGFloat = shakeT < 1 ? (Int(shakeT * 12) % 2 == 0 ? 0.5 : -0.5) : 0
        let bob: CGFloat = nodding ? -0.5 : 0
        fisher.position = CGPoint(x: fisherCenterX + shakeX, y: dockTop + bob)
    }

    /// AI-art fisher: idle/idle_b alternate slowly, pull while hooking, a fidget frame (or a squash-hop)
    /// now and then, a 1pt head nod on lo-fi beats. The line is re-anchored to each frame's painted tip.
    private func updateArtFisher(_ dt: Double, pulling: Bool, calm: Bool, _ a: ArtFrames) {
        artIdleIn -= dt
        if artIdleIn <= 0 {
            artIdle = (artIdle + 1) % a.idle.count
            artIdleIn = artIdle == 0 ? Double.random(in: 1.6...3.2) : Double.random(in: 0.9...1.8)
        }

        if !calm { fidget = nil }
        if var f = fidget {
            f.acc += dt
            let hold = f.frames.isEmpty ? 0.6 : 1.3
            fidget = f.acc < hold ? f : nil
            if f.frames.isEmpty && artHopT >= 1 { artHopT = 0 }
        } else if calm {
            fidgetIn -= dt
            if fidgetIn <= 0 {
                fidgetIn = fx.lofiMix > 0.5 ? Double.random(in: 14...30) : Double.random(in: 9...22)
                fidget = (a.fidget.map { [$0.texture] } ?? [], 0, 0)
                CharacterAudio.shared.play(.fidget, skin: skinID)
            }
        }

        if calm && fx.rainMix > 0.5 && fidget == nil {
            shakeIn -= dt
            if shakeIn <= 0 {
                shakeIn = Double.random(in: 20...40)
                shakeT = 0
                let box = fisherBox
                for _ in 0..<6 {
                    emit(at: CGPoint(x: box.midX + CGFloat.random(in: -5...5), y: box.maxY - 3),
                         v: CGVector(dx: CGFloat.random(in: -14...14), dy: CGFloat.random(in: 4...12)),
                         color: NSColor(hex: 0xB9D6F2), life: 0.5, gravity: 40)
                }
            }
        }
        if shakeT < 1 { shakeT = min(1, shakeT + dt / 0.45) }

        let frame: ArtFrame
        if pulling { frame = a.pull }
        else if fidget != nil, let f = a.fidget { frame = f }
        else { frame = a.idle[artIdle % a.idle.count] }
        if fisher.texture !== frame.texture { fisher.texture = frame.texture }
        artFrame = frame

        // Squash-hop (skins without a fidget frame, and the Big Catch cheer): squash → stretch → settle.
        var sy: CGFloat = 1, lift: CGFloat = 0
        if artHopT < 1 {
            artHopT = min(1, artHopT + dt / 0.5)
            let k = CGFloat(artHopT)
            if k < 0.25 { sy = 1 - 0.07 * sin(k / 0.25 * .pi) }
            else { let u = (k - 0.25) / 0.75; sy = 1 + 0.04 * sin(u * .pi); lift = (sin(u * .pi) * 2).rounded() / 2 }
        }
        // Lo-fi nod: the head dips 1pt on the beat (squash anchored at the dock, so the dock stays put).
        let nodding = !pulling && fidget == nil && artHopT >= 1 && fx.lofiMix > 0.3 && music.playing
            && music.phase < 0.2 && music.pulse > 0.2
        if nodding { sy *= 1 - 1 / max(8, frame.content.maxY * artScale) }
        fisher.yScale = sy
        let shakeX: CGFloat = shakeT < 1 ? (Int(shakeT * 12) % 2 == 0 ? 0.5 : -0.5) : 0
        fisher.position = CGPoint(x: fisherCenterX + shakeX, y: dockTop + lift)
        artTip = artTipPoint(frame, yScale: sy)
        artTip.x += shakeX
    }

    /// A fish leaps far from the line now and then.
    private func updateJump(_ dt: Double, calm: Bool) {
        if var j = jump {
            j.t = min(1, j.t + dt / 0.75)
            let k = CGFloat(j.t)
            jumper.position = CGPoint(x: j.x + 9 * k, y: waterY - 2 + 8 * sin(.pi * k))
            jumper.zRotation = 0.7 - 1.4 * k
            if !j.splashed && k > 0.05 {
                j.splashed = true
                splash(at: CGPoint(x: j.x, y: waterY - 1), count: 3, color: NSColor(hex: 0xBFE3FF))
            }
            if j.t >= 1 {
                jumper.isHidden = true
                let p = CGPoint(x: j.x + 9, y: waterY - 1)
                splash(at: p, count: 4, color: NSColor(hex: 0xBFE3FF))
                ripple(at: p, big: false)
                jump = nil
            } else {
                jump = j
            }
            return
        }
        guard calm else { return }
        jumpIn -= dt
        guard jumpIn <= 0 else { return }
        jumpIn = Double.random(in: 25...60)
        var ranges: [ClosedRange<CGFloat>] = []
        if slotCenter.x - 34 > rightStart + 14 { ranges.append((rightStart + 14)...(slotCenter.x - 34)) }
        if leftEnd - 26 > rodTipRest.x + 10 { ranges.append((rodTipRest.x + 10)...(leftEnd - 26)) }
        guard let r = ranges.randomElement() else { return }
        jumper.isHidden = false
        jump = (0, CGFloat.random(in: r), false)
    }

    // MARK: Math

    private func easeOut(_ t: Double) -> Double { 1 - pow(1 - t, 3) }
    private func easeInOut(_ t: Double) -> Double { t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2 }
    /// Quadratic from a (k=0) to b (k=1) whose apex reaches roughly `peak`.
    private func quad(_ a: CGFloat, _ peak: CGFloat, _ b: CGFloat, _ k: CGFloat) -> CGFloat {
        let c = 2 * peak - (a + b) / 2
        let u = 1 - k
        return u * u * a + 2 * u * k * c + k * k * b
    }
}
