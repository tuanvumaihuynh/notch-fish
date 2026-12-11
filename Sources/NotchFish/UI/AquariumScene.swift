import AppKit
import Combine
import SpriteKit

/// What the pointer is hovering in the tank (published to the SwiftUI overlay).
final class AquariumHover: ObservableObject {
    struct Info: Equatable {
        let speciesID: String
        let point: CGPoint   // SwiftUI coordinates (top-left origin), just above the fish
    }
    @Published var info: Info?
}

/// Owns the long-lived SKView + scene so switching sidebar sections doesn't rebuild the tank.
final class AquariumStage {
    static var shared: AquariumStage?
    let view: AquariumSKView
    let scene: AquariumScene
    let hover = AquariumHover()

    static func get(_ game: Game) -> AquariumStage {
        if let s = shared { return s }
        let s = AquariumStage(game: game)
        shared = s
        return s
    }

    private init(game: Game) {
        view = AquariumSKView(frame: NSRect(x: 0, y: 0, width: 960, height: 640))
        view.preferredFramesPerSecond = 30
        view.ignoresSiblingOrder = true
        view.allowsTransparency = false
        scene = AquariumScene(size: CGSize(width: 960, height: 640), game: game)
        scene.hover = hover
        view.presentScene(scene)
    }

    func setVisible(_ visible: Bool) {
        view.isPaused = !visible
        if !visible { hover.info = nil }
    }
}

/// SKView that forwards pointer movement to the scene for hover tags.
final class AquariumSKView: SKView {
    private var area: NSTrackingArea?
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let a = area { removeTrackingArea(a) }
        let a = NSTrackingArea(rect: bounds, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                               owner: self, userInfo: nil)
        addTrackingArea(a)
        area = a
    }
    override func mouseMoved(with event: NSEvent) {
        (scene as? AquariumScene)?.pointerMoved(to: convert(event.locationInWindow, from: nil))
    }
    override func mouseExited(with event: NSEvent) { (scene as? AquariumScene)?.pointerMoved(to: nil) }
}

/// A fish swimming in the tank: container moves, inner sprite flips/bobs.
final class TankFish: SKNode {
    let species: Species
    let sprite: SKSpriteNode
    var facing: CGFloat = 1
    let cruise: CGFloat

    init(species: Species) {
        self.species = species
        let tex = FishArt.texture(for: species)
        tex.filteringMode = .nearest
        sprite = SKSpriteNode(texture: tex)
        let px: CGFloat
        switch species.rarity {
        case .common, .uncommon: px = 3
        case .rare, .epic: px = 4
        case .legendary, .mythic: px = 5
        }
        sprite.size = CGSize(width: tex.size().width * px, height: tex.size().height * px)
        cruise = CGFloat.random(in: 28...56) * (species.rarity >= .legendary ? 0.7 : 1)
        super.init()
        addChild(sprite)
        // Gentle bob + tail wiggle (independent of the wander path).
        let bob = SKAction.sequence([
            .moveBy(x: 0, y: 3, duration: Double.random(in: 1.1...1.6)),
            .moveBy(x: 0, y: -3, duration: Double.random(in: 1.1...1.6)),
        ])
        bob.timingMode = .easeInEaseOut
        sprite.run(.repeatForever(bob))
        let wiggle = SKAction.sequence([.scaleY(to: 0.94, duration: 0.35), .scaleY(to: 1.0, duration: 0.35)])
        wiggle.timingMode = .easeInEaseOut
        sprite.run(.repeatForever(wiggle))
    }

    required init?(coder: NSCoder) { fatalError() }

    func face(_ dir: CGFloat, animated: Bool = true) {
        guard dir != 0, (dir > 0) != (facing > 0) else { return }
        facing = dir > 0 ? 1 : -1
        if animated { sprite.run(.scaleX(to: facing, duration: 0.22), withKey: "turn") } else { sprite.xScale = facing }
    }
}

final class AquariumScene: SKScene {
    let game: Game
    weak var hover: AquariumHover?

    /// Height of the SwiftUI glass bar at the top; fish stay below it.
    var topInset: CGFloat = 110
    var bottomInset: CGFloat = 70   // recent-catch strip
    private let sandHeight: CGFloat = 44

    private let environment = SKNode()
    private let fishLayer = SKNode()
    private var bubbles: SKEmitterNode?
    private var fish: [String: TankFish] = [:]
    private var hovered: TankFish?
    private var lastPointer: CGPoint?
    private var cancellables: Set<AnyCancellable> = []
    private var builtSize: CGSize = .zero
    private var syncedOnce = false

    init(size: CGSize, game: Game) {
        self.game = game
        super.init(size: size)
        anchorPoint = .zero
        scaleMode = .resizeFill
        backgroundColor = NSColor(srgbRed: 0.03, green: 0.09, blue: 0.14, alpha: 1)
        addChild(environment)
        fishLayer.zPosition = 20
        addChild(fishLayer)

        game.$dex
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.syncFish(animated: true) }
            .store(in: &cancellables)
        game.on { [weak self] e in
            if case .caught(let r) = e { DispatchQueue.main.async { self?.celebrate(r) } }
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    override func didMove(to view: SKView) {
        rebuildEnvironment()
        syncFish(animated: false)
    }

    override func didChangeSize(_ oldSize: CGSize) {
        guard size.width > 10, size.height > 10 else { return }
        if abs(size.width - builtSize.width) > 1 || abs(size.height - builtSize.height) > 1 {
            rebuildEnvironment()
            for f in fish.values { f.position = clamp(f.position) }
        }
    }

    // MARK: Bounds

    private var swimRect: CGRect {
        let minY = sandHeight + 14
        let maxY = max(minY + 40, size.height - topInset - 14)
        return CGRect(x: 40, y: minY + bottomInset * 0.3, width: max(80, size.width - 80),
                      height: max(40, maxY - minY - bottomInset * 0.3))
    }

    private func clamp(_ p: CGPoint) -> CGPoint {
        let r = swimRect
        return CGPoint(x: min(max(p.x, r.minX), r.maxX), y: min(max(p.y, r.minY), r.maxY))
    }

    private func randomPoint() -> CGPoint {
        let r = swimRect
        return CGPoint(x: CGFloat.random(in: r.minX...r.maxX), y: CGFloat.random(in: r.minY...r.maxY))
    }

    // MARK: Environment

    private func rebuildEnvironment() {
        guard size.width > 10, size.height > 10 else { return }
        builtSize = size
        environment.removeAllChildren()

        // Water gradient.
        let bg = SKSpriteNode(texture: AquaTextures.gradient)
        bg.anchorPoint = .zero
        bg.size = size
        bg.zPosition = -10
        environment.addChild(bg)

        // Light rays from the surface.
        let rayCount = max(3, Int(size.width / 220))
        for i in 0..<rayCount {
            let ray = SKSpriteNode(texture: AquaTextures.ray)
            ray.anchorPoint = CGPoint(x: 0.5, y: 1)
            ray.size = CGSize(width: CGFloat.random(in: 90...170), height: size.height * 1.15)
            ray.position = CGPoint(x: size.width * (CGFloat(i) + 0.5) / CGFloat(rayCount) + CGFloat.random(in: -40...40),
                                   y: size.height + 10)
            ray.zRotation = CGFloat.random(in: -0.28 ... -0.12)
            ray.blendMode = .add
            ray.alpha = CGFloat.random(in: 0.05...0.1)
            ray.zPosition = -5
            let a = SKAction.sequence([.fadeAlpha(to: CGFloat.random(in: 0.02...0.05), duration: Double.random(in: 4...7)),
                                       .fadeAlpha(to: CGFloat.random(in: 0.08...0.13), duration: Double.random(in: 4...7))])
            a.timingMode = .easeInEaseOut
            let sway = SKAction.sequence([.rotate(byAngle: 0.05, duration: Double.random(in: 6...9)),
                                          .rotate(byAngle: -0.05, duration: Double.random(in: 6...9))])
            sway.timingMode = .easeInEaseOut
            ray.run(.repeatForever(.group([a, sway])))
            environment.addChild(ray)
        }

        // Sand.
        let sand = SKSpriteNode(texture: AquaTextures.sand(widthPx: Int(size.width / 4) + 1))
        sand.anchorPoint = .zero
        sand.size = CGSize(width: CGFloat(Int(size.width / 4) + 1) * 4, height: sandHeight)
        sand.position = .zero
        sand.zPosition = 5
        environment.addChild(sand)

        // Rocks.
        for _ in 0..<max(2, Int(size.width / 320)) {
            let rock = SKSpriteNode(texture: AquaTextures.rock(variant: Int.random(in: 0...2)))
            rock.anchorPoint = CGPoint(x: 0.5, y: 0)
            rock.size = CGSize(width: rock.texture!.size().width * 4, height: rock.texture!.size().height * 4)
            rock.position = CGPoint(x: CGFloat.random(in: 40...(size.width - 40)), y: sandHeight - 14)
            rock.zPosition = 6
            environment.addChild(rock)
        }

        // Seaweed (sways from its base).
        let weedCount = max(5, Int(size.width / 110))
        for i in 0..<weedCount {
            let h = Int.random(in: 14...32)
            let weed = SKSpriteNode(texture: AquaTextures.seaweed(height: h, variant: i % 3))
            weed.anchorPoint = CGPoint(x: 0.5, y: 0)
            weed.size = CGSize(width: weed.texture!.size().width * 4, height: CGFloat(h) * 4)
            weed.position = CGPoint(x: CGFloat(i) / CGFloat(weedCount) * size.width + CGFloat.random(in: 10...60),
                                    y: sandHeight - 10)
            weed.zPosition = Bool.random() ? 4 : 25   // some in front of fish
            weed.alpha = weed.zPosition > 20 ? 0.92 : 0.8
            let amp = CGFloat.random(in: 0.04...0.08)
            let sway = SKAction.sequence([.rotate(toAngle: amp, duration: Double.random(in: 1.8...2.8)),
                                          .rotate(toAngle: -amp, duration: Double.random(in: 1.8...2.8))])
            sway.timingMode = .easeInEaseOut
            weed.run(.repeatForever(sway))
            environment.addChild(weed)
        }

        // Rising bubbles.
        let e = SKEmitterNode()
        e.particleTexture = AquaTextures.bubble
        e.particleBirthRate = max(1.5, size.width / 300)
        e.particleLifetime = 11
        e.particleLifetimeRange = 3
        e.particlePositionRange = CGVector(dx: size.width, dy: 0)
        e.position = CGPoint(x: size.width / 2, y: sandHeight)
        e.emissionAngle = .pi / 2
        e.emissionAngleRange = 0.15
        e.particleSpeed = 34
        e.particleSpeedRange = 18
        e.xAcceleration = 0
        e.particleAlpha = 0.45
        e.particleAlphaRange = 0.2
        e.particleAlphaSpeed = -0.03
        e.particleScale = 0.28
        e.particleScaleRange = 0.2
        e.zPosition = 8
        e.advanceSimulationTime(10)
        environment.addChild(e)
        bubbles = e
    }

    // MARK: Fish

    func syncFish(animated: Bool) {
        guard size.width > 10 else { return }
        let caught = Set(game.dex.filter { $0.value.count > 0 }.map(\.key))
        // Remove (e.g. after reset).
        for (id, f) in fish where !caught.contains(id) {
            f.removeFromParent()
            fish[id] = nil
        }
        for id in caught where fish[id] == nil {
            guard let s = Catalog.byID[id], !s.isBoss else { continue }
            add(s, drop: animated && syncedOnce)
        }
        syncedOnce = true
    }

    private func add(_ s: Species, drop: Bool) {
        let f = TankFish(species: s)
        fish[s.id] = f
        fishLayer.addChild(f)
        f.zPosition = CGFloat(s.rarity.rawValue)
        if drop {
            let x = CGFloat.random(in: swimRect.minX...swimRect.maxX)
            f.position = CGPoint(x: x, y: size.height + 30)
            splash(at: CGPoint(x: x, y: size.height - topInset + 10))
            let target = CGPoint(x: x + CGFloat.random(in: -60...60), y: CGFloat.random(in: swimRect.midY...swimRect.maxY))
            let fall = SKAction.move(to: clamp(target), duration: 1.3)
            fall.timingMode = .easeOut
            f.sprite.zRotation = -0.5
            f.sprite.run(.rotate(toAngle: 0, duration: 1.1, shortestUnitArc: true))
            f.run(.sequence([fall, .run { [weak self, weak f] in if let f { self?.wander(f) } }]))
        } else {
            f.position = randomPoint()
            f.face(Bool.random() ? 1 : -1, animated: false)
            f.run(.sequence([.wait(forDuration: Double.random(in: 0...2)),
                             .run { [weak self, weak f] in if let f { self?.wander(f) } }]))
        }
    }

    private func wander(_ f: TankFish) {
        let roll = Double.random(in: 0..<1)
        var target = randomPoint()
        var speed = f.cruise
        if roll < 0.15 {
            // Dart: short, quick burst.
            target = clamp(CGPoint(x: f.position.x + CGFloat.random(in: -140...140), y: f.position.y + CGFloat.random(in: -30...30)))
            speed *= 3.2
        } else if roll < 0.35 {
            // Short drift, mostly horizontal.
            target = clamp(CGPoint(x: f.position.x + CGFloat.random(in: -120...120), y: f.position.y + CGFloat.random(in: -18...18)))
        }
        let dx = target.x - f.position.x
        if abs(dx) > 4 { f.face(dx) }
        let dist = hypot(dx, target.y - f.position.y)
        let move = SKAction.move(to: target, duration: max(0.4, Double(dist / speed)))
        move.timingMode = .easeInEaseOut
        let pause = SKAction.wait(forDuration: Double.random(in: 0.3...2.8))
        f.run(.sequence([move, pause, .run { [weak self, weak f] in if let f { self?.wander(f) } }]), withKey: "wander")
    }

    private func celebrate(_ r: CatchResult) {
        guard let f = fish[r.speciesID], f.parent != nil, !(view?.isPaused ?? true) else { return }
        // A happy little loop + bubble burst for a repeat catch.
        burst(at: f.position, count: 8)
        f.run(.sequence([.scale(to: 1.25, duration: 0.15), .scale(to: 1.0, duration: 0.3)]))
    }

    private func splash(at p: CGPoint) {
        burst(at: p, count: 14)
    }

    private func burst(at p: CGPoint, count: Int) {
        for _ in 0..<count {
            let b = SKSpriteNode(texture: AquaTextures.bubble)
            let s = CGFloat.random(in: 4...9)
            b.size = CGSize(width: s, height: s)
            b.position = CGPoint(x: p.x + CGFloat.random(in: -12...12), y: p.y + CGFloat.random(in: -8...8))
            b.alpha = 0.8
            b.zPosition = 30
            fishLayer.addChild(b)
            let rise = SKAction.moveBy(x: CGFloat.random(in: -16...16), y: CGFloat.random(in: 30...80), duration: Double.random(in: 0.8...1.6))
            rise.timingMode = .easeOut
            b.run(.sequence([.group([rise, .fadeOut(withDuration: 1.4)]), .removeFromParent()]))
        }
    }

    // MARK: Hover

    func pointerMoved(to viewPoint: CGPoint?) {
        lastPointer = viewPoint
        refreshHover()
    }

    private func refreshHover() {
        guard let view, let vp = lastPointer else {
            if hovered != nil { setHovered(nil) }
            return
        }
        let p = convertPoint(fromView: vp)
        var best: TankFish?
        for f in fish.values {
            let fr = f.sprite.calculateAccumulatedFrame()
            let r = CGRect(x: f.position.x + fr.minX - 6, y: f.position.y + fr.minY - 6, width: fr.width + 12, height: fr.height + 12)
            if r.contains(p), best == nil || f.zPosition > best!.zPosition { best = f }
        }
        if best !== hovered { setHovered(best) }
        _ = view
    }

    private func setHovered(_ f: TankFish?) {
        hovered?.sprite.removeAction(forKey: "hoverGlow")
        hovered?.sprite.colorBlendFactor = 0
        hovered = f
        if let f {
            f.sprite.color = .white
            f.sprite.run(.colorize(withColorBlendFactor: 0.18, duration: 0.12), withKey: "hoverGlow")
        }
        publishHover()
    }

    private func publishHover() {
        guard let hover else { return }
        guard let f = hovered, let view else {
            if hover.info != nil { hover.info = nil }
            return
        }
        let top = CGPoint(x: f.position.x, y: f.position.y + f.sprite.size.height / 2 + 8)
        let vp = convertPoint(toView: top)
        let ui = CGPoint(x: vp.x, y: view.bounds.height - vp.y)
        let info = AquariumHover.Info(speciesID: f.species.id, point: ui)
        if let old = hover.info, old.speciesID == info.speciesID,
           abs(old.point.x - ui.x) < 1, abs(old.point.y - ui.y) < 1 { return }
        hover.info = info
    }

    override func update(_ currentTime: TimeInterval) {
        if hovered != nil {
            refreshHover()
            publishHover()
        }
    }
}

// MARK: - Procedural textures

enum AquaTextures {
    private static func image(width: Int, height: Int, draw: (CGContext) -> Void) -> CGImage {
        let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        draw(ctx)
        return ctx.makeImage()!
    }

    private static func cg(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor { NSColor(hex: hex, alpha: a).cgColor }

    static let gradient: SKTexture = {
        let img = image(width: 4, height: 256) { c in
            let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                               colors: [cg(0x05121C), cg(0x0A2B42), cg(0x12507A)] as CFArray,
                               locations: [0, 0.55, 1])!
            c.drawLinearGradient(g, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: 256), options: [])
        }
        return SKTexture(cgImage: img)
    }()

    static let ray: SKTexture = {
        let img = image(width: 64, height: 256) { c in
            let h = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                               colors: [cg(0xBFF4FF, 0), cg(0xBFF4FF, 1), cg(0xBFF4FF, 0)] as CFArray,
                               locations: [0, 0.5, 1])!
            c.drawLinearGradient(h, start: .zero, end: CGPoint(x: 64, y: 0), options: [])
            c.setBlendMode(.destinationIn)
            let v = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                               colors: [cg(0xFFFFFF, 0), cg(0xFFFFFF, 1)] as CFArray, locations: [0, 1])!
            c.drawLinearGradient(v, start: .zero, end: CGPoint(x: 0, y: 256), options: [])
        }
        return SKTexture(cgImage: img)
    }()

    static let bubble: SKTexture = {
        let img = image(width: 32, height: 32) { c in
            c.setStrokeColor(cg(0xDDF6FF, 0.9))
            c.setLineWidth(3)
            c.strokeEllipse(in: CGRect(x: 3, y: 3, width: 26, height: 26))
            c.setFillColor(cg(0xFFFFFF, 0.85))
            c.fillEllipse(in: CGRect(x: 18, y: 18, width: 6, height: 6))
            c.setFillColor(cg(0xBFEFFF, 0.12))
            c.fillEllipse(in: CGRect(x: 4, y: 4, width: 24, height: 24))
        }
        return SKTexture(cgImage: img)
    }()

    /// Pixel grid → nearest-filtered texture. Rows top first.
    private static func pixels(_ w: Int, _ h: Int, _ color: (Int, Int) -> UInt32?) -> SKTexture {
        var data = [UInt8](repeating: 0, count: w * h * 4)
        for y in 0..<h {
            for x in 0..<w {
                guard let hex = color(x, y) else { continue }
                let i = (y * w + x) * 4
                data[i] = UInt8((hex >> 16) & 0xFF)
                data[i + 1] = UInt8((hex >> 8) & 0xFF)
                data[i + 2] = UInt8(hex & 0xFF)
                data[i + 3] = 255
            }
        }
        let img: CGImage = data.withUnsafeMutableBytes { buf in
            let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            return ctx.makeImage()!
        }
        let t = SKTexture(cgImage: img)
        t.filteringMode = .nearest
        return t
    }

    static func sand(widthPx w: Int) -> SKTexture {
        let h = 11
        var rng = SystemRandomNumberGenerator()
        // Dune profile: top rows partially empty.
        let dune = (0..<w).map { x -> Int in
            let v = sin(Double(x) * 0.09) * 1.2 + sin(Double(x) * 0.031 + 1.7) * 1.3
            return max(0, min(3, Int((v + 2.4).rounded())))
        }
        let colors: [UInt32] = [0xC9A86A, 0xB89458, 0xD8BC80, 0xA9844A]
        var grid = [[UInt32?]](repeating: [UInt32?](repeating: nil, count: w), count: h)
        for y in 0..<h {
            for x in 0..<w where y >= dune[x] {
                let depth = Double(y) / Double(h)
                var c = colors[Int.random(in: 0..<colors.count, using: &rng)]
                if depth > 0.6 && Int.random(in: 0..<3, using: &rng) == 0 { c = 0x8E6E3C }
                if y == dune[x] { c = 0xE4CC94 }
                grid[y][x] = c
            }
        }
        return pixels(w, h) { x, y in grid[y][x] }
    }

    static func seaweed(height h: Int, variant: Int) -> SKTexture {
        let palettes: [[UInt32]] = [[0x2E8B57, 0x3FB06E, 0x1F6B43], [0x2A9D8F, 0x48C1B0, 0x1D7268], [0x6A994E, 0x8FBF5E, 0x4C7336]]
        let p = palettes[variant % palettes.count]
        let w = 7
        let phase = Double.random(in: 0...6)
        return pixels(w, h) { x, y in
            let t = Double(h - y)                          // from base
            let center = 3 + Int((sin(t * 0.45 + phase) * 1.6).rounded())
            let half = t < 3 ? 1 : (y < 3 ? 0 : 1)
            if abs(x - center) <= half {
                if x == center + half { return p[2] }
                if x == center - half { return p[1] }
                return p[0]
            }
            // Little leaves.
            if Int(t) % 6 == 2 && (x == center + 2 || x == center - 2) && Int(t) > 3 { return p[1] }
            return nil
        }
    }

    static func rock(variant: Int) -> SKTexture {
        let shapes: [[String]] = [
            ["..aaaa..", ".abbbba.", "abbbbbbc", "bbbbbbcc", "bbbbbccc"],
            ["...aa...", "..abba..", ".abbbbc.", "abbbbbcc", "bbbbbccc", "bbbbcccc"],
            [".aaa.", "abbbc", "bbbcc"],
        ]
        let rows = shapes[variant % shapes.count]
        let pal: [Character: UInt32] = ["a": 0x7D8597, "b": 0x5C6377, "c": 0x434A5C]
        let w = rows.map(\.count).max() ?? 1
        return pixels(w, rows.count) { x, y in
            let r = Array(rows[y])
            return x < r.count ? pal[r[x]] : nil
        }
    }
}
