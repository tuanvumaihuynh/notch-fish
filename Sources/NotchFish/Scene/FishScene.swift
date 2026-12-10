import SpriteKit
import AppKit

/// The strip: a fisher on a dock left of the notch, line into the water, the catch yanked out of the notch.
/// Renders `game.phase` every frame; never ticks the game (the platform does).
final class FishScene: SKScene {
    let game: Game
    /// Notch x-range in scene coordinates (nil on screens without a notch).
    var notchRange: ClosedRange<CGFloat>? { didSet { layout() } }

    // MARK: Nodes
    private let world = SKNode()
    private let water = SKSpriteNode(color: NSColor(hex: 0x0A1A2F), size: .zero)
    private let waterTop = SKSpriteNode(color: NSColor(hex: 0x2B6CA3), size: .zero)
    private var waves: [SKSpriteNode] = []
    private var shadows: [(node: SKSpriteNode, speed: CGFloat)] = []

    private let dock = SKSpriteNode(color: NSColor(hex: 0x7A5233), size: .zero)
    private let postL = SKSpriteNode(color: NSColor(hex: 0x5A3B24), size: .zero)
    private let postR = SKSpriteNode(color: NSColor(hex: 0x5A3B24), size: .zero)
    private let fisher = SKSpriteNode(texture: FishArt.fisher(pulling: false))
    private let rod = SKSpriteNode(color: NSColor(hex: 0xC8A165), size: .zero)
    private let line = SKSpriteNode(color: NSColor(white: 0.9, alpha: 0.75), size: .zero)
    private let bobber = SKSpriteNode(texture: FishArt.bobber)
    private let struggle = SKSpriteNode()

    private let exclaim = SKLabelNode(fontNamed: "Menlo-Bold")
    private let biteBarBG = SKSpriteNode(color: NSColor(white: 0.25, alpha: 1), size: .zero)
    private let biteBar = SKSpriteNode(color: .systemYellow, size: .zero)
    private let glowL = SKSpriteNode(color: .systemYellow, size: .zero)
    private let glowR = SKSpriteNode(color: .systemYellow, size: .zero)
    private let bossLabel = SKLabelNode(fontNamed: "Menlo-Bold")

    private let reelNode = SKNode()
    private let reelBG = SKSpriteNode(color: NSColor(white: 0.18, alpha: 1), size: .zero)
    private let reelZone = SKSpriteNode(color: NSColor(hex: 0x3DDC84), size: .zero)
    private let reelPerfect = SKSpriteNode(color: NSColor(hex: 0xFFD166), size: .zero)
    private let reelNeedle = SKSpriteNode(color: .white, size: .zero)
    private let reelTimeBG = SKSpriteNode(color: NSColor(white: 0.15, alpha: 1), size: .zero)
    private let reelTime = SKSpriteNode(color: NSColor(hex: 0x4DA3FF), size: .zero)
    private let reelName = SKLabelNode(fontNamed: "Menlo-Bold")
    private var pips: [SKSpriteNode] = []

    private let goldLabel = SKLabelNode(fontNamed: "Menlo-Bold")
    private let pearlLabel = SKLabelNode(fontNamed: "Menlo-Bold")
    private let runLabel = SKLabelNode(fontNamed: "Menlo-Bold")
    private let offerDot = SKSpriteNode(color: NSColor(hex: 0xB46BFF), size: CGSize(width: 5, height: 5))
    private let flash = SKSpriteNode(color: .white, size: .zero)
    private let pauseOverlay = SKSpriteNode(color: NSColor(white: 0, alpha: 1), size: .zero)
    private let pauseLabel = SKLabelNode(fontNamed: "Menlo-Bold")

    private var particles: [SKSpriteNode] = []
    private var nextParticle = 0

    // MARK: Layout state
    private var px: CGFloat = 2
    private var waterY: CGFloat = 12
    private var fisherX: CGFloat = 0
    private var bobberRestX: CGFloat = 0
    private var reelX0: CGFloat = 0
    private var reelW: CGFloat = 120
    private var leftTextMinX: CGFloat = 70

    // MARK: Anim state
    private var time: Double = 0
    private var lastUpdate: TimeInterval = 0
    private var castT: CGFloat = 1          // 0→1 while the bobber flies out
    private var lineSnapTimer: Double = 0   // line hidden after snap / catch
    private var lastGold = -1, lastPearls = -1, lastCasts = -1, lastBossNext = false, lastPaused = false
    private var lastKind: PhaseKind?
    private var lastHits = -1
    private var bossActive = false

    private var rodTip: CGPoint { CGPoint(x: bobberRestX - 4, y: size.height - 3) }
    private var notchMidX: CGFloat { notchRange.map { ($0.lowerBound + $0.upperBound) / 2 } ?? bobberRestX }

    // MARK: Init

    init(size: CGSize, game: Game) {
        self.game = game
        super.init(size: size)
        backgroundColor = .black
        scaleMode = .resizeFill
        anchorPoint = .zero
        build()
        layout()
        game.on { [weak self] event in self?.handle(event) }
    }

    required init?(coder: NSCoder) { fatalError() }

    override func didChangeSize(_ oldSize: CGSize) {
        if world.parent != nil { layout() }
    }

    private func build() {
        addChild(world)
        for n in [water, waterTop, dock, postL, postR] { n.anchorPoint = .zero; world.addChild(n) }
        water.zPosition = 0; waterTop.zPosition = 2
        dock.zPosition = 3; postL.zPosition = 3; postR.zPosition = 3
        for n in [rod, line] {
            n.anchorPoint = CGPoint(x: 0, y: 0.5)
            n.zPosition = 6
            world.addChild(n)
        }

        for i in 0..<40 {
            let w = SKSpriteNode(color: NSColor(hex: 0x5FA8E0, alpha: 0.55), size: CGSize(width: i % 3 == 0 ? 4 : 2, height: 1))
            w.anchorPoint = .zero
            w.zPosition = 2
            world.addChild(w)
            waves.append(w)
        }
        let shapes: [FishShape] = [.small, .long, .small, .round, .eel]
        let speeds: [CGFloat] = [7, -10, 13, -6, 9]
        for (i, shape) in shapes.enumerated() {
            let n = SKSpriteNode(texture: FishArt.silhouette(shape, color: 0x3C78B0))
            n.alpha = 0.32
            n.zPosition = 1
            n.anchorPoint = CGPoint(x: 0.5, y: 0)
            world.addChild(n)
            shadows.append((n, speeds[i]))
        }

        fisher.anchorPoint = CGPoint(x: 0.5, y: 0); fisher.zPosition = 5; world.addChild(fisher)
        bobber.zPosition = 7; world.addChild(bobber)
        struggle.zPosition = 1.5; struggle.alpha = 0.55
        struggle.isHidden = true; world.addChild(struggle)

        exclaim.text = "!"
        exclaim.fontSize = 13
        exclaim.fontColor = .systemYellow
        exclaim.verticalAlignmentMode = .bottom
        exclaim.zPosition = 12
        exclaim.isHidden = true
        world.addChild(exclaim)
        for n in [biteBarBG, biteBar] { n.anchorPoint = .zero; n.zPosition = 12; n.isHidden = true; world.addChild(n) }
        biteBar.zPosition = 13
        for g in [glowL, glowR] { g.anchorPoint = CGPoint(x: 0.5, y: 0); g.zPosition = 14; g.isHidden = true; world.addChild(g) }
        bossLabel.text = "☠ BOSS"
        bossLabel.fontSize = 9
        bossLabel.fontColor = NSColor(hex: 0xFF4F4F)
        bossLabel.verticalAlignmentMode = .center
        bossLabel.zPosition = 16
        bossLabel.isHidden = true
        world.addChild(bossLabel)

        reelNode.zPosition = 15
        reelNode.isHidden = true
        world.addChild(reelNode)
        for n in [reelBG, reelZone, reelPerfect, reelTimeBG, reelTime] { n.anchorPoint = .zero; reelNode.addChild(n) }
        reelZone.zPosition = 1; reelPerfect.zPosition = 2; reelTime.zPosition = 1
        reelNeedle.anchorPoint = CGPoint(x: 0.5, y: 0)
        reelNeedle.zPosition = 3
        reelNode.addChild(reelNeedle)
        reelName.fontSize = 7
        reelName.verticalAlignmentMode = .bottom
        reelName.horizontalAlignmentMode = .left
        reelNode.addChild(reelName)
        for _ in 0..<6 {
            let p = SKSpriteNode(color: NSColor(white: 0.35, alpha: 1), size: CGSize(width: 3, height: 3))
            p.anchorPoint = .zero
            reelNode.addChild(p)
            pips.append(p)
        }

        for l in [goldLabel, pearlLabel, runLabel] {
            l.fontSize = 9
            l.verticalAlignmentMode = .center
            l.zPosition = 30
            addChild(l)
        }
        goldLabel.horizontalAlignmentMode = .left
        goldLabel.fontColor = NSColor(hex: 0xFFD166)
        pearlLabel.horizontalAlignmentMode = .left
        pearlLabel.fontColor = NSColor(hex: 0xE8F1FF)
        runLabel.horizontalAlignmentMode = .right
        runLabel.fontColor = NSColor(white: 0.75, alpha: 1)
        offerDot.zPosition = 31
        offerDot.isHidden = true
        addChild(offerDot)

        for _ in 0..<64 {
            let p = SKSpriteNode(color: .white, size: CGSize(width: 2, height: 2))
            p.isHidden = true
            p.zPosition = 21
            world.addChild(p)
            particles.append(p)
        }

        flash.anchorPoint = .zero
        flash.alpha = 0
        flash.zPosition = 40
        flash.blendMode = .add
        addChild(flash)

        pauseOverlay.anchorPoint = .zero
        pauseOverlay.alpha = 0.6
        pauseOverlay.zPosition = 50
        pauseOverlay.isHidden = true
        addChild(pauseOverlay)
        pauseLabel.fontSize = 9
        pauseLabel.fontColor = NSColor(white: 0.85, alpha: 1)
        pauseLabel.verticalAlignmentMode = .center
        pauseLabel.zPosition = 51
        pauseLabel.isHidden = true
        addChild(pauseLabel)
    }

    private func layout() {
        let W = size.width, H = size.height
        guard W > 0, H > 0 else { return }
        px = H >= 30 ? 2 : 1.5
        waterY = (H * 0.36).rounded()

        if let n = notchRange {
            fisherX = n.lowerBound - 40
            bobberRestX = n.lowerBound - 7
            reelX0 = n.upperBound + 16
        } else {
            fisherX = W * 0.35
            bobberRestX = fisherX + 40
            reelX0 = bobberRestX + 34
        }
        reelW = max(60, min(170, W - 84 - reelX0))

        water.size = CGSize(width: W, height: waterY)
        water.position = .zero
        waterTop.size = CGSize(width: W, height: 1)
        waterTop.position = CGPoint(x: 0, y: waterY - 1)
        for (i, w) in waves.enumerated() {
            w.position = CGPoint(x: CGFloat(i) * (W / CGFloat(waves.count)) + CGFloat((i * 37) % 11),
                                 y: waterY - 3 - CGFloat(i % 3) * 2)
        }
        for (i, s) in shadows.enumerated() {
            if let t = s.node.texture {
                s.node.size = CGSize(width: t.size().width * px * 0.75, height: t.size().height * px * 0.75)
            }
            s.node.position = CGPoint(x: CGFloat(i) * W / CGFloat(shadows.count) + 20, y: CGFloat(1 + (i % 3) * 2))
            s.node.xScale = s.speed < 0 ? -1 : 1
        }

        dock.size = CGSize(width: 30, height: 2)
        dock.position = CGPoint(x: fisherX - 16, y: waterY)
        postL.size = CGSize(width: 2, height: waterY)
        postL.position = CGPoint(x: fisherX - 14, y: 0)
        postR.size = CGSize(width: 2, height: waterY)
        postR.position = CGPoint(x: fisherX + 10, y: 0)
        fisher.size = CGSize(width: 8 * px, height: 8 * px)
        fisher.position = CGPoint(x: fisherX, y: waterY + 2)
        bobber.size = CGSize(width: 3 * px * 0.75, height: 4 * px * 0.75)

        let hand = CGPoint(x: fisherX + 2.5 * px, y: waterY + 2 + 4 * px)
        stretch(rod, from: hand, to: rodTip, thickness: 1)

        exclaim.position = CGPoint(x: bobberRestX + 6, y: waterY + 2)
        biteBarBG.size = CGSize(width: 24, height: 2)
        biteBarBG.position = CGPoint(x: bobberRestX - 12, y: 2)
        biteBar.position = biteBarBG.position
        biteBar.size = CGSize(width: 24, height: 2)
        if let n = notchRange {
            glowL.size = CGSize(width: 2, height: H); glowL.position = CGPoint(x: n.lowerBound - 1, y: 0)
            glowR.size = CGSize(width: 2, height: H); glowR.position = CGPoint(x: n.upperBound + 1, y: 0)
        } else {
            glowL.size = .zero; glowR.size = .zero
        }
        bossLabel.position = CGPoint(x: reelX0 + reelW / 2, y: H - 6)

        let barY = (H / 2 - 3).rounded()
        reelBG.size = CGSize(width: reelW, height: 6); reelBG.position = CGPoint(x: reelX0, y: barY)
        reelZone.position.y = barY; reelZone.size.height = 6
        reelPerfect.position.y = barY; reelPerfect.size.height = 6
        reelNeedle.size = CGSize(width: 2, height: 10); reelNeedle.position.y = barY - 2
        reelTimeBG.size = CGSize(width: reelW, height: 1); reelTimeBG.position = CGPoint(x: reelX0, y: barY - 4)
        reelTime.position = reelTimeBG.position; reelTime.size.height = 1
        reelName.position = CGPoint(x: reelX0, y: barY + 8)
        for (i, p) in pips.enumerated() {
            p.position = CGPoint(x: reelX0 + reelW - CGFloat(i + 1) * 5 + 2, y: barY + 9)
        }

        goldLabel.position = CGPoint(x: 10, y: H / 2)
        runLabel.position = CGPoint(x: W - 16, y: H / 2)
        offerDot.position = CGPoint(x: W - 8, y: H / 2)
        flash.size = CGSize(width: W, height: H)
        pauseOverlay.size = CGSize(width: W, height: H)
        pauseLabel.position = CGPoint(x: notchRange.map { $0.lowerBound / 2 } ?? W / 2, y: H / 2)
        lastGold = -1 // force HUD refresh
        lastCasts = -1
    }

    // MARK: Frame loop

    override func update(_ currentTime: TimeInterval) {
        let dt = lastUpdate == 0 ? 0 : min(0.1, currentTime - lastUpdate)
        lastUpdate = currentTime
        time += dt

        animateWater(CGFloat(dt))
        updateHUD()

        let kind = game.phaseKind
        if kind != lastKind { phaseChanged(to: kind) }

        var bobberPos = CGPoint(x: bobberRestX, y: waterY - 1)
        var lineTaut = false
        switch game.phase {
        case .waiting:
            bobberPos.y += CGFloat(sin(time * 3)) * 0.8
        case .bite(let species, let remaining, let total):
            bobberPos.y = waterY - 4 + CGFloat.random(in: -1...1)
            bobberPos.x += CGFloat.random(in: -0.8...0.8)
            let pulse = CGFloat(abs(sin(time * 12)))
            exclaim.alpha = 0.6 + 0.4 * pulse
            exclaim.setScale(1 + 0.15 * pulse)
            let frac = CGFloat(max(0, remaining / total))
            biteBar.size.width = 24 * frac
            biteBar.color = frac < 0.35 ? .systemRed : .systemYellow
            let g = 0.35 + 0.6 * CGFloat(abs(sin(time * 9)))
            glowL.alpha = g; glowR.alpha = g
            if species.isBoss { bossLabel.alpha = CGFloat(abs(sin(time * 8))) }
        case .reeling(let reel):
            bobberPos.y = waterY - 5
            bobberPos.x += CGFloat(sin(time * 23)) * 1.5
            lineTaut = true
            renderReel(reel)
            struggle.position = CGPoint(x: bobberPos.x + CGFloat(sin(time * 7)) * 6, y: waterY - 6)
            struggle.xScale = cos(time * 7) > 0 ? 1 : -1
            if reel.species.isBoss { bossLabel.alpha = 0.5 + 0.5 * CGFloat(abs(sin(time * 6))) }
        case .result:
            bobberPos = CGPoint(x: rodTip.x, y: rodTip.y - 6 + CGFloat(sin(time * 4)))
        }

        // Cast flight overrides the bobber position.
        if castT < 1 {
            castT = min(1, castT + CGFloat(dt) / 0.35)
            let a = CGPoint(x: rodTip.x, y: rodTip.y - 6)
            let b = CGPoint(x: bobberRestX, y: waterY - 1)
            let mid = CGPoint(x: (a.x + b.x) / 2 + 10, y: size.height + 2)
            bobberPos = bezier(a, mid, b, castT)
            if castT >= 1 {
                Sound.shared.play(.splash)
                splash(at: b, count: 6, color: NSColor(hex: 0x9FD3FF))
            }
        }
        bobber.position = bobberPos

        if lineSnapTimer > 0 {
            lineSnapTimer -= dt
            line.isHidden = true
        } else {
            line.isHidden = false
            var tip = rodTip
            if lineTaut { tip.x += CGFloat(sin(time * 31)) * 0.6 }
            stretch(line, from: tip, to: CGPoint(x: bobberPos.x, y: bobberPos.y + 2), thickness: 1)
        }

        let pulling = kind == .reeling || (kind == .bite && Int(time * 10) % 2 == 0)
        fisher.texture = FishArt.fisher(pulling: pulling)

        let paused = game.isPaused
        if paused != lastPaused {
            lastPaused = paused
            pauseOverlay.isHidden = !paused
            pauseLabel.isHidden = !paused
            pauseLabel.text = game.cameraPaused ? "📷 camera on · paused" : "zz paused"
        }
        if !offerDot.isHidden { offerDot.alpha = 0.45 + 0.55 * CGFloat(abs(sin(time * 3))) }
    }

    private func phaseChanged(to kind: PhaseKind) {
        lastKind = kind
        let biting = kind == .bite
        exclaim.isHidden = !biting
        biteBar.isHidden = !biting
        biteBarBG.isHidden = !biting
        glowL.isHidden = !biting || notchRange == nil
        glowR.isHidden = glowL.isHidden
        reelNode.isHidden = kind != .reeling
        struggle.isHidden = kind != .reeling
        if kind == .waiting || kind == .result { bossActive = false }
        bossLabel.isHidden = !bossActive
        if case .reeling(let reel) = game.phase {
            struggle.texture = FishArt.silhouette(reel.species.shape, color: 0x0A1626)
            if let t = struggle.texture {
                let scale: CGFloat = reel.species.isBoss ? 1.2 : 0.8
                struggle.size = CGSize(width: t.size().width * px * scale, height: t.size().height * px * scale)
            }
            reelName.text = reel.species.isBoss ? "☠ \(reel.species.name)" : "???"
            reelName.fontColor = reel.species.isBoss ? NSColor(hex: 0xFF4F4F) : NSColor(white: 0.6, alpha: 1)
            lastHits = -1
        }
    }

    private func renderReel(_ r: Reel) {
        let w = reelW
        reelZone.size.width = w * CGFloat(r.zoneWidth)
        reelZone.position.x = reelX0 + w * CGFloat(r.zoneCenter - r.zoneWidth / 2)
        reelPerfect.size.width = max(2, w * CGFloat(r.perfectWidth))
        reelPerfect.position.x = reelX0 + w * CGFloat(r.zoneCenter - r.perfectWidth / 2)
        reelNeedle.position.x = reelX0 + w * CGFloat(r.needle)
        let tf = r.timeLeft / r.timeTotal
        reelTime.size.width = w * CGFloat(max(0, tf))
        reelTime.color = tf < 0.3 ? .systemRed : NSColor(hex: 0x4DA3FF)
        if r.hits != lastHits {
            lastHits = r.hits
            for (i, p) in pips.enumerated() {
                let slot = r.needed - 1 - i  // pips laid out right-to-left
                p.isHidden = i >= r.needed
                p.color = slot < r.hits ? NSColor(hex: 0x3DDC84) : NSColor(white: 0.35, alpha: 1)
            }
        }
    }

    private func animateWater(_ dt: CGFloat) {
        let W = size.width
        for (i, w) in waves.enumerated() {
            w.position.x -= dt * (5 + CGFloat(i % 3) * 2)
            if w.position.x < -4 { w.position.x += W + 8 }
            w.alpha = 0.3 + 0.35 * CGFloat(abs(sin(time * 1.3 + Double(i))))
        }
        for s in shadows {
            s.node.position.x += s.speed * dt
            if s.speed > 0, s.node.position.x > W + 20 { s.node.position.x = -20 }
            if s.speed < 0, s.node.position.x < -20 { s.node.position.x = W + 20 }
        }
    }

    private func updateHUD() {
        if game.gold != lastGold || game.pearls != lastPearls {
            lastGold = game.gold; lastPearls = game.pearls
            goldLabel.text = "G \(compact(game.gold))"
            pearlLabel.text = "◉ \(game.pearls)"
            pearlLabel.position = CGPoint(x: goldLabel.frame.maxX + 8, y: size.height / 2)
            leftTextMinX = pearlLabel.frame.maxX + 8
        }
        if game.run.casts != lastCasts || game.bossIsNext != lastBossNext {
            lastCasts = game.run.casts; lastBossNext = game.bossIsNext
            if game.bossIsNext {
                runLabel.text = "☠ boss"
                runLabel.fontColor = NSColor(hex: 0xFF6B6B)
            } else {
                runLabel.text = "⛵\(game.run.casts)/\(Game.castsPerRun)"
                runLabel.fontColor = NSColor(white: 0.75, alpha: 1)
            }
        }
        let hasOffer = game.offer != nil
        if offerDot.isHidden == hasOffer { offerDot.isHidden = !hasOffer }
    }

    // MARK: Events

    private func handle(_ event: GameEvent) {
        switch event {
        case .cast:
            castT = 0
            lineSnapTimer = 0
            Sound.shared.play(.cast)
        case .bite(let s):
            Sound.shared.play(.bite)
            Haptics.tap(.alignment)
            exclaim.fontColor = s.isBoss ? NSColor(hex: 0xFF4F4F) : .systemYellow
            glowL.color = s.isBoss ? .systemRed : .systemYellow
            glowR.color = glowL.color
            splash(at: CGPoint(x: bobberRestX, y: waterY), count: 4, color: NSColor(hex: 0x9FD3FF))
        case .bossIncoming:
            bossActive = true
            bossLabel.isHidden = false
            Sound.shared.play(.boss)
            shake(intensity: 2.5, duration: 0.6)
            flashScreen(NSColor(hex: 0xFF2020), alpha: 0.25)
        case .reelStart:
            Sound.shared.play(.splash)
            Haptics.tap(.levelChange)
        case .reelHit(let perfect):
            Sound.shared.play(perfect ? .perfect : .hit)
            Haptics.tap(perfect ? .levelChange : .generic)
            let x = reelNeedle.position.x
            let c = perfect ? NSColor(hex: 0xFFD166) : NSColor(hex: 0x3DDC84)
            burst(at: CGPoint(x: x, y: size.height / 2), color: c, count: perfect ? 10 : 5, speed: 14)
            reelBG.run(.sequence([.colorize(with: c, colorBlendFactor: 1, duration: 0.02),
                                  .colorize(with: NSColor(white: 0.18, alpha: 1), colorBlendFactor: 1, duration: 0.2)]))
            if perfect {
                floatText("PERFECT!", at: CGPoint(x: x, y: size.height - 9), color: NSColor(hex: 0xFFD166), size: 8)
            }
        case .reelMiss:
            Sound.shared.play(.miss)
            shake(intensity: 1.5, duration: 0.25)
            reelBG.run(.sequence([.colorize(with: .systemRed, colorBlendFactor: 1, duration: 0.02),
                                  .colorize(with: NSColor(white: 0.18, alpha: 1), colorBlendFactor: 1, duration: 0.3)]))
        case .caught(let r):
            playCatch(r)
        case .escaped:
            Sound.shared.play(.escape)
            lineSnapTimer = 0.6
            splash(at: CGPoint(x: bobberRestX, y: waterY), count: 8, color: NSColor(hex: 0x9FD3FF))
            floatText("escaped…", at: CGPoint(x: fisherX - 24, y: size.height * 0.62),
                      color: NSColor(white: 0.55, alpha: 1), size: 8, align: .right)
        case .augmentOffered:
            Sound.shared.play(.augment)
            offerDot.isHidden = false
            burst(at: offerDot.position, color: NSColor(hex: 0xB46BFF), count: 8, speed: 10)
        case .runEnded(let s):
            Sound.shared.play(.runEnd)
            let text = s.bossCaught ? "Expedition #\(s.number) ✓ \(s.bossName)!" : "Expedition #\(s.number) done"
            floatText(text, at: CGPoint(x: fisherX - 24, y: 3),
                      color: s.bossCaught ? NSColor(hex: 0xFFB627) : NSColor(white: 0.8, alpha: 1), size: 8,
                      align: .right, delay: 1.6, hold: 2.4)
        case .pulled(let pulls):
            Sound.shared.play(.gachaPull)
            if let best = pulls.map(\.item.rarity).max() {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { Sound.shared.play(.gachaReveal(best)) }
            }
        case .upgraded:
            Sound.shared.play(.coin)
        }
    }

    // MARK: The catch moment

    private func playCatch(_ r: CatchResult) {
        let s = r.species
        lineSnapTimer = 1.4
        Sound.shared.play(.catchFanfare(s.rarity))
        Haptics.tap(.levelChange)

        let tex = r.mimic ? FishArt.mimic : FishArt.texture(for: s)
        let fish = SKSpriteNode(texture: tex)
        var scale = px * (s.isBoss ? 1.3 : 1)
        let maxH = size.height - 6
        if tex.size().height * scale > maxH { scale = maxH / tex.size().height }
        fish.size = CGSize(width: tex.size().width * scale, height: tex.size().height * scale)
        fish.zPosition = 20
        let start = CGPoint(x: notchRange != nil ? notchMidX - 20 : bobberRestX, y: waterY - 4)
        let end = CGPoint(x: fisherX - 18 - fish.size.width / 2, y: waterY + fish.size.height / 2 + 2)
        let peak = CGPoint(x: (start.x + end.x) / 2, y: size.height + fish.size.height)
        fish.position = start
        fish.xScale = -1 // flies back toward the fisher
        world.addChild(fish)

        let color = s.rarity.nsColor
        splash(at: CGPoint(x: start.x, y: waterY), count: 10, color: NSColor(hex: 0x9FD3FF))
        let flight: TimeInterval = 0.5
        var trailTick = 0
        let arc = SKAction.customAction(withDuration: flight) { [weak self] node, elapsed in
            guard let self else { return }
            let t = min(1, CGFloat(elapsed) / CGFloat(flight))
            let e = 1 - (1 - t) * (1 - t)
            node.position = self.bezier(start, peak, end, e)
            node.zRotation = sin(t * .pi * 3) * 0.5 * (1 - t)
            trailTick += 1
            if trailTick % 2 == 0 {
                self.spawnParticle(at: node.position, color: color,
                                   velocity: CGVector(dx: CGFloat.random(in: -6...6), dy: CGFloat.random(in: -8...0)),
                                   life: 0.45)
            }
        }
        let land = SKAction.run { [weak self] in
            guard let self else { return }
            if s.rarity >= .epic || r.perfect {
                self.burst(at: end, color: color, count: s.rarity >= .legendary ? 24 : 14, speed: 22)
            }
            if r.mimic { self.shake(intensity: 2, duration: 0.3) }
        }
        fish.run(.sequence([
            arc, land,
            .scale(to: 1.25, duration: 0.06), .scale(to: 1, duration: 0.1),
            .wait(forDuration: 1.0),
            .group([.fadeOut(withDuration: 0.35), .moveBy(x: 0, y: 4, duration: 0.35)]),
            .removeFromParent(),
        ]))
        if s.rarity >= .rare {
            flashScreen(color, alpha: s.rarity >= .legendary ? 0.6 : s.rarity == .epic ? 0.35 : 0.18)
        }
        if s.rarity >= .legendary { shake(intensity: 2, duration: 0.5) }

        // Name + weight on the top row, rewards on the bottom row, right-aligned left of the fish.
        let anchorX = end.x - fish.size.width / 2 - 6
        let name = r.mimic ? "MIMIC! >:(" : "\(s.name) \(kg(r.weightKg))"
        let nameLabel = floatText(name, at: CGPoint(x: anchorX, y: size.height * 0.6),
                                  color: r.mimic ? .systemRed : color, size: 8, align: .right, delay: 0.35, hold: 1.4)
        if nameLabel.frame.minX < leftTextMinX { nameLabel.text = r.mimic ? "MIMIC!" : s.name } // avoid HUD overlap
        if nameLabel.frame.minX < leftTextMinX { nameLabel.fontSize = 7 }
        var tags: [(String, NSColor)] = []
        tags.append((r.mimic ? "+0g" : "+\(compact(r.gold))g", NSColor(hex: 0xFFD166)))
        if r.pearls > 0 { tags.append(("+\(r.pearls)◉", NSColor(hex: 0xE8F1FF))) }
        if r.count > 1 { tags.append(("x\(r.count)", NSColor(hex: 0x4DA3FF))) }
        if r.isNew { tags.append(("NEW!", NSColor(hex: 0x3DDC84))) }
        if r.perfect { tags.append(("PERFECT", NSColor(hex: 0xFFB627))) }
        if r.auto { tags.append(("auto", NSColor(white: 0.55, alpha: 1))) }
        var x = anchorX
        for (i, tag) in tags.enumerated() {
            let l = floatText(tag.0, at: CGPoint(x: x, y: 3), color: tag.1, size: 7, align: .right,
                              delay: 0.45 + Double(i) * 0.08, hold: 1.4)
            x -= l.frame.width + 4
            if x < leftTextMinX { break }
        }
    }

    // MARK: FX helpers

    @discardableResult
    private func floatText(_ text: String, at p: CGPoint, color: NSColor, size: CGFloat,
                           align: SKLabelHorizontalAlignmentMode = .center, delay: TimeInterval = 0,
                           hold: TimeInterval = 0.6) -> SKLabelNode {
        let l = SKLabelNode(fontNamed: "Menlo-Bold")
        l.text = text
        l.fontSize = size
        l.fontColor = color
        l.horizontalAlignmentMode = align
        l.verticalAlignmentMode = .bottom
        l.position = p
        l.zPosition = 25
        world.addChild(l)
        l.alpha = 0
        l.run(.sequence([
            .wait(forDuration: delay),
            .group([.fadeIn(withDuration: 0.05),
                    .sequence([.scale(to: 1.2, duration: 0.07), .scale(to: 1, duration: 0.06)])]),
            .wait(forDuration: hold),
            .group([.moveBy(x: 0, y: 3, duration: 0.3), .fadeOut(withDuration: 0.3)]),
            .removeFromParent(),
        ]))
        return l
    }

    private func spawnParticle(at p: CGPoint, color: NSColor, velocity: CGVector, life: TimeInterval) {
        let n = particles[nextParticle]
        nextParticle = (nextParticle + 1) % particles.count
        n.removeAllActions()
        n.isHidden = false
        n.alpha = 1
        n.color = color
        n.position = p
        n.setScale(1)
        n.run(.sequence([
            .group([.move(by: CGVector(dx: velocity.dx * life, dy: velocity.dy * life), duration: life),
                    .fadeOut(withDuration: life), .scale(to: 0.4, duration: life)]),
            .hide(),
        ]))
    }

    private func burst(at p: CGPoint, color: NSColor, count: Int, speed: CGFloat) {
        for i in 0..<count {
            let a = CGFloat(i) / CGFloat(count) * .pi * 2 + CGFloat.random(in: -0.3...0.3)
            let v = speed * CGFloat.random(in: 0.6...1.2)
            spawnParticle(at: p, color: i % 3 == 0 ? .white : color,
                          velocity: CGVector(dx: cos(a) * v, dy: sin(a) * v * 0.6), life: 0.5)
        }
    }

    private func splash(at p: CGPoint, count: Int, color: NSColor) {
        for _ in 0..<count {
            spawnParticle(at: p, color: color,
                          velocity: CGVector(dx: CGFloat.random(in: -14...14), dy: CGFloat.random(in: 6...18)), life: 0.35)
        }
    }

    private func shake(intensity: CGFloat, duration: TimeInterval) {
        world.removeAction(forKey: "shake")
        world.position = .zero
        let steps = max(1, Int(duration / 0.03))
        var actions: [SKAction] = []
        for _ in 0..<steps {
            actions.append(.move(to: CGPoint(x: CGFloat.random(in: -intensity...intensity),
                                             y: CGFloat.random(in: -intensity...intensity) * 0.5), duration: 0.03))
        }
        actions.append(.move(to: .zero, duration: 0.03))
        world.run(.sequence(actions), withKey: "shake")
    }

    private func flashScreen(_ color: NSColor, alpha: CGFloat) {
        flash.removeAllActions()
        flash.color = color
        flash.alpha = alpha
        flash.run(.fadeOut(withDuration: 0.35))
    }

    private func stretch(_ node: SKSpriteNode, from a: CGPoint, to b: CGPoint, thickness: CGFloat) {
        let dx = b.x - a.x, dy = b.y - a.y
        node.position = a
        node.size = CGSize(width: max(1, hypot(dx, dy)), height: thickness)
        node.zRotation = atan2(dy, dx)
    }

    private func bezier(_ a: CGPoint, _ c: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint {
        let u = 1 - t
        return CGPoint(x: u * u * a.x + 2 * u * t * c.x + t * t * b.x,
                       y: u * u * a.y + 2 * u * t * c.y + t * t * b.y)
    }

    private func kg(_ w: Double) -> String {
        w >= 100 ? String(format: "%.0fkg", w) : w >= 1 ? String(format: "%.1fkg", w) : String(format: "%.2fkg", w)
    }

    private func compact(_ n: Int) -> String {
        n >= 1_000_000 ? String(format: "%.1fM", Double(n) / 1_000_000)
            : n >= 10_000 ? String(format: "%.1fk", Double(n) / 1000) : "\(n)"
    }

    // MARK: Input

    override func mouseDown(with event: NSEvent) { game.press() }
}
