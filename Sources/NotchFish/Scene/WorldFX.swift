import SpriteKit
import AppKit

/// Visuals for the rare world events on the strip: shooting star, cat thief, seagull, golden hour.
/// No text — everything is told with pixels. All nodes and particles are pooled (no per-frame allocation).
final class WorldFX {
    private enum Mode { case idle, running, tapped, ended }

    private(set) var event: WorldEvent?
    private var mode: Mode = .idle
    private var t: Double = 0           // seconds since the current mode began
    private var startedAt: Double = 0

    // Layout
    private var W: CGFloat = 425, H: CGFloat = 32, waterY: CGFloat = 9
    private var leftEnd: CGFloat = 120, rightStart: CGFloat = 305
    private var fisherBox = CGRect(x: 12, y: 0, width: 28, height: 26)
    private var bobber = CGPoint(x: 106, y: 8)

    // Shooting star
    private let star = SKSpriteNode(texture: WorldFX.tex(WorldFX.starGrid, WorldFX.starPal))
    private let starGlow = SKSpriteNode(texture: FishArt.glow(0xCFE4FF, size: 32))
    private var trail: [SKSpriteNode] = []
    private var trailPts: [CGPoint]
    private var trailHead = 0
    private var trailAcc: CGFloat = 0
    private var starPos = CGPoint.zero
    private var sparkAcc: Double = 0

    // Cat thief
    private let cat = SKSpriteNode()
    private let catFish = SKSpriteNode(texture: WorldFX.tex(WorldFX.fishGrid, WorldFX.fishPal))
    private let catWalkA = WorldFX.tex(WorldFX.catWalkA, WorldFX.catPal)
    private let catWalkB = WorldFX.tex(WorldFX.catWalkB, WorldFX.catPal)
    private let catSneak = WorldFX.tex(WorldFX.catSneak, WorldFX.catPal)
    private let catLeap = WorldFX.tex(WorldFX.catLeapGrid, WorldFX.catPal)
    private var catX: CGFloat = 0
    private var catStep: CGFloat = 0
    private var leapDone = false

    // Seagull
    private let gull = SKSpriteNode()
    private let gullUp = WorldFX.tex(WorldFX.gullUpGrid, WorldFX.gullPal)
    private let gullDown = WorldFX.tex(WorldFX.gullDownGrid, WorldFX.gullPal)
    private var gullPos = CGPoint.zero
    private var gullFrom = CGPoint.zero

    // Golden hour
    private let goldMul = SKSpriteNode(color: .white, size: .zero)
    private let goldGlow = SKSpriteNode(texture: FishArt.vGradient(top: 0x000000, bottom: 0x7A4A12))
    private var goldMix: CGFloat = 0
    private var motes: [SKSpriteNode] = []

    // Particles
    private struct P { let node: SKSpriteNode; var v: CGVector; var life: Double; let maxLife: Double; let gravity: CGFloat; let twinkle: Bool }
    private var pool: [SKSpriteNode] = []
    private var live: [P] = []

    /// True while something tappable/fast is on screen (strip should run at 30fps).
    var isBusy: Bool { (mode != .idle && event != .goldenHour) || !live.isEmpty }
    /// True while golden hour drifts (slow motion; 15fps is plenty).
    var isLively: Bool { goldMix > 0.01 }

    init(parent: SKNode) {
        trailPts = Array(repeating: .zero, count: 14)
        star.zPosition = 1.2
        star.size = CGSize(width: 3, height: 3)
        star.isHidden = true
        parent.addChild(star)
        starGlow.blendMode = .add
        starGlow.size = CGSize(width: 14, height: 14)
        starGlow.zPosition = 1.1
        starGlow.isHidden = true
        parent.addChild(starGlow)
        for i in 0..<trailPts.count {
            let s = SKSpriteNode(color: i < 4 ? .white : NSColor(hex: 0xBFD8FF), size: CGSize(width: 1, height: 1))
            s.zPosition = 1.0
            s.isHidden = true
            parent.addChild(s)
            trail.append(s)
        }

        cat.anchorPoint = CGPoint(x: 0.5, y: 0)
        cat.zPosition = 6.5
        cat.isHidden = true
        parent.addChild(cat)
        catFish.size = CGSize(width: 5, height: 3)
        catFish.zPosition = 0.1
        catFish.isHidden = true
        cat.addChild(catFish)

        gull.zPosition = 8.6
        gull.isHidden = true
        parent.addChild(gull)

        goldMul.blendMode = .multiply
        goldMul.anchorPoint = .zero
        goldMul.zPosition = 44
        goldMul.isHidden = true
        parent.addChild(goldMul)
        goldGlow.blendMode = .add
        goldGlow.anchorPoint = .zero
        goldGlow.zPosition = 2.9
        goldGlow.isHidden = true
        parent.addChild(goldGlow)
        for _ in 0..<10 {
            let m = SKSpriteNode(color: NSColor(hex: 0xFFE3A0), size: CGSize(width: 1, height: 1))
            m.zPosition = 9.5
            m.isHidden = true
            parent.addChild(m)
            motes.append(m)
        }

        for _ in 0..<40 {
            let p = SKSpriteNode(color: .white, size: CGSize(width: 1, height: 1))
            p.zPosition = 19.5
            p.isHidden = true
            parent.addChild(p)
            pool.append(p)
        }
    }

    func layout(size: CGSize, waterY: CGFloat, leftEnd: CGFloat, rightStart: CGFloat, fisherBox: CGRect, bobber: CGPoint) {
        W = size.width; H = size.height
        self.waterY = waterY
        self.leftEnd = leftEnd
        self.rightStart = rightStart
        self.fisherBox = fisherBox
        self.bobber = bobber
        goldMul.size = size
        goldGlow.size = CGSize(width: size.width, height: max(1, size.height - waterY))
        goldGlow.position = CGPoint(x: 0, y: waterY)
        for (i, m) in motes.enumerated() { m.position = moteHome(i) }
    }

    // MARK: Events

    func start(_ e: WorldEvent) {
        clear()
        event = e
        mode = .running
        t = 0
        switch e {
        case .shootingStar:
            starPos = CGPoint(x: W + 4, y: H - 2)
            for i in trailPts.indices { trailPts[i] = starPos }
            star.isHidden = false; starGlow.isHidden = false
            for s in trail { s.isHidden = false; s.alpha = 0 }
        case .catThief:
            catX = W + 8
            cat.texture = catSneak
            cat.size = CGSize(width: 12, height: 6)
            cat.xScale = 1
            cat.position = CGPoint(x: catX, y: waterY)
            cat.isHidden = false
            catFish.isHidden = true
        case .seagull:
            gullFrom = CGPoint(x: W + 8, y: H - 4)
            gullPos = gullFrom
            gull.texture = gullUp
            gull.size = CGSize(width: 10, height: 5)
            gull.isHidden = false
        case .goldenHour:
            goldMul.isHidden = false; goldGlow.isHidden = false
            for m in motes { m.isHidden = false; m.alpha = 0 }
        }
    }

    func end(_ e: WorldEvent, tapped: Bool) {
        guard e == event else { return }
        mode = tapped ? .tapped : .ended
        t = 0
        leapDone = false
        switch e {
        case .shootingStar:
            if tapped {
                // A burst where the star is + a sprinkle of tiny stars falling across both wings.
                let at = visible(starPos)
                burst(at: at, colors: [0xFFFFFF, 0xFFE9A8, 0xBFD8FF], count: 16, speed: 22, gravity: 6, life: 0.9)
                for i in 0..<12 {
                    let x = i % 2 == 0 ? CGFloat.random(in: (fisherBox.maxX + 6)...max(fisherBox.maxX + 7, leftEnd - 4))
                                       : CGFloat.random(in: (rightStart + 4)...max(rightStart + 5, W - 40))
                    emit(CGPoint(x: x, y: H - CGFloat.random(in: 0...4)),
                         v: CGVector(dx: CGFloat.random(in: -3...3), dy: -CGFloat.random(in: 4...9)),
                         color: i % 3 == 0 ? 0xFFE9A8 : 0xFFFFFF, life: Double.random(in: 1.2...2.0), gravity: 0, twinkle: true)
                }
            }
        case .catThief:
            cat.xScale = -1   // turn around (art faces left)
            if tapped {
                cat.texture = catLeap
                burst(at: CGPoint(x: catX, y: waterY + 3), colors: [0xE08A3C, 0xFFD2A0, 0xFFFFFF], count: 10,
                      speed: 14, gravity: 30, life: 0.5)
            } else {
                catFish.isHidden = false
                catFish.position = CGPoint(x: -6.5, y: 2.5)   // in its mouth (local space; flipped with the cat)
                cat.texture = catWalkA
            }
        case .seagull:
            gullFrom = gullPos
            if tapped {
                for i in 0..<12 {
                    emit(gullPos, v: CGVector(dx: CGFloat.random(in: -10...10), dy: CGFloat.random(in: -2...10)),
                         color: i % 3 == 0 ? 0xB9C3CC : 0xFFFFFF, life: Double.random(in: 0.9...1.5), gravity: 6, twinkle: false)
                }
            }
        case .goldenHour:
            break
        }
    }

    // MARK: Frame

    func update(dt: Double, time: Double, remaining: Double) {
        updateParticles(dt)
        updateGold(dt, time: time)
        guard let e = event, mode != .idle else { return }
        t += dt
        switch e {
        case .shootingStar: updateStar(dt, remaining: remaining)
        case .catThief: updateCat(dt, remaining: remaining)
        case .seagull: updateGull(dt, time: time, remaining: remaining)
        case .goldenHour: if mode != .running { finish() }
        }
    }

    // MARK: Shooting star

    private func updateStar(_ dt: Double, remaining: Double) {
        if mode == .running {
            let k = CGFloat(min(1, max(0, 1 - remaining / WorldEvent.shootingStar.duration)))
            let from = CGPoint(x: W + 4, y: H - 2), to = CGPoint(x: -14, y: waterY + 7)
            let prev = starPos
            starPos = CGPoint(x: from.x + (to.x - from.x) * k, y: from.y + (to.y - from.y) * k + sin(k * .pi) * 2)
            trailAcc += hypot(starPos.x - prev.x, starPos.y - prev.y)
            while trailAcc >= 1.5 {
                trailAcc -= 1.5
                trailHead = (trailHead + 1) % trailPts.count
                trailPts[trailHead] = starPos
            }
            sparkAcc += dt
            if sparkAcc > 0.07 {
                sparkAcc = 0
                emit(CGPoint(x: starPos.x + 2, y: starPos.y), v: CGVector(dx: CGFloat.random(in: 2...8), dy: -CGFloat.random(in: 1...4)),
                     color: Bool.random() ? 0xFFE9A8 : 0xDDE9FF, life: 0.8, gravity: 2, twinkle: true)
            }
            star.position = starPos
            starGlow.position = starPos
            let flick = CGFloat(0.85 + 0.15 * sin(t * 23))
            star.alpha = flick
            starGlow.alpha = 0.55 * flick
            let n = trailPts.count
            for i in 0..<n {
                let p = trailPts[(trailHead - i + n) % n]
                trail[i].position = p
                trail[i].alpha = (1 - CGFloat(i) / CGFloat(n)) * 0.9
            }
        } else {
            // Fade out (tapped: it already burst).
            let a = CGFloat(max(0, 1 - t / (mode == .tapped ? 0.15 : 0.6)))
            star.alpha = a; starGlow.alpha = 0.55 * a
            for (i, s) in trail.enumerated() { s.alpha = min(s.alpha, a * (1 - CGFloat(i) / CGFloat(trail.count))) }
            if a <= 0 { finish() }
        }
    }

    // MARK: Cat thief

    private func updateCat(_ dt: Double, remaining: Double) {
        let target = fisherBox.maxX + 7
        let from = W + 8
        switch mode {
        case .running:
            // Stop-and-go sneak: s(k) = k − sin(2πnk)/(2πn) has n still moments along the way.
            let k = min(1, max(0, (1 - remaining / WorldEvent.catThief.duration) / 0.92))
            let n = 4.0
            let s = k - sin(2 * .pi * n * k) / (2 * .pi * n)
            let x = from + (target - from) * CGFloat(s)
            catStep += abs(x - catX)
            catX = x
            let speed = 1 - cos(2 * .pi * n * k)   // 0 when paused
            if k >= 1 || speed < 0.35 {
                cat.texture = catSneak
            } else {
                cat.texture = Int(catStep / 2.5) % 2 == 0 ? catWalkA : catWalkB
            }
            cat.position = CGPoint(x: catX.rounded(), y: waterY)
        case .tapped:
            // Yowl → leap (arc), then bolt off to the right.
            if t < 0.45 {
                let k = CGFloat(t / 0.45)
                cat.texture = catLeap
                cat.position = CGPoint(x: catX + 10 * k, y: waterY + 9 * sin(.pi * k))
            } else {
                if !leapDone { leapDone = true; catX += 10 }
                catX += CGFloat(dt) * 190
                catStep += CGFloat(dt) * 190
                cat.texture = Int(catStep / 3) % 2 == 0 ? catWalkA : catWalkB
                cat.position = CGPoint(x: catX.rounded(), y: waterY)
            }
            if cat.position.x > W + 10 { finish() }
        case .ended:
            // Got the snack: trot off with a fish in its mouth (a beat to gloat first).
            if t > 0.35 {
                catX += CGFloat(dt) * 120
                catStep += CGFloat(dt) * 120
                cat.texture = Int(catStep / 3) % 2 == 0 ? catWalkA : catWalkB
            }
            cat.position = CGPoint(x: catX.rounded(), y: waterY + (Int(catStep / 3) % 2 == 0 ? 0 : 0.5))
            if catX > W + 10 { finish() }
        case .idle: break
        }
    }

    // MARK: Seagull

    private func updateGull(_ dt: Double, time: Double, remaining: Double) {
        let center = CGPoint(x: bobber.x, y: waterY + 9)
        let rx: CGFloat = 13, ry: CGFloat = 4
        var flapRate = 7.0
        let prev = gullPos
        switch mode {
        case .running:
            let elapsed = WorldEvent.seagull.duration - remaining
            let ang = elapsed * 2.1
            let orbit = CGPoint(x: center.x + rx * CGFloat(cos(ang)), y: center.y + ry * CGFloat(sin(ang)))
            if elapsed < 2.2 {
                // Swoop in low along the strip toward the bobber, then join the circle.
                let k = CGFloat(elapsed / 2.2)
                let e = k * k * (3 - 2 * k)
                let ctrl = CGPoint(x: (gullFrom.x + orbit.x) / 2, y: waterY + 2)
                let u = 1 - e
                gullPos = CGPoint(x: u * u * gullFrom.x + 2 * u * e * ctrl.x + e * e * orbit.x,
                                  y: u * u * gullFrom.y + 2 * u * e * ctrl.y + e * e * orbit.y)
                flapRate = k < 0.5 ? 3 : 7
            } else {
                gullPos = orbit
            }
        case .tapped:
            // Flee up and out to the left, flapping hard.
            gullPos.x -= CGFloat(dt) * 150
            gullPos.y = min(H + 8, gullPos.y + CGFloat(dt) * 26)
            flapRate = 16
            if gullPos.x < -12 || gullPos.y > H + 6 { finish() }
        case .ended:
            gullPos.x += CGFloat(dt) * 90
            gullPos.y = min(H + 8, gullPos.y + CGFloat(dt) * 10)
            if gullPos.x > W + 12 { finish() }
        case .idle: break
        }
        let dx = gullPos.x - prev.x
        if abs(dx) > 0.01 { gull.xScale = dx < 0 ? 1 : -1 }   // art faces left
        gull.texture = sin(time * flapRate * 2 * .pi / 2) > 0 ? gullUp : gullDown
        gull.position = CGPoint(x: (gullPos.x * 2).rounded() / 2, y: (gullPos.y * 2).rounded() / 2)
    }

    // MARK: Golden hour

    private func updateGold(_ dt: Double, time: Double) {
        let target: CGFloat = event == .goldenHour && mode == .running ? 1 : 0
        if goldMix == target && target == 0 { return }
        goldMix += (target - goldMix) * CGFloat(min(1, dt * 0.8))
        if abs(goldMix - target) < 0.004 { goldMix = target }
        let k = goldMix
        // Multiply warms every colour; the additive band glows near the water like a low sun.
        goldMul.color = NSColor(red: 1, green: 1 - 0.05 * k, blue: 1 - 0.14 * k, alpha: 1)
        goldGlow.alpha = 0.8 * k
        for (i, m) in motes.enumerated() {
            let ph = time * (0.18 + Double(i) * 0.021) + Double(i) * 1.7
            var p = moteHome(i)
            p.x += CGFloat(sin(ph)) * 9
            p.y += CGFloat((ph * 2.3).truncatingRemainder(dividingBy: 14))
            if p.y > H - 1 { p.y -= 14 }
            m.position = CGPoint(x: p.x.rounded(), y: p.y.rounded())
            m.alpha = k * CGFloat(0.25 + 0.6 * max(0, sin(time * 1.3 + Double(i) * 2.2)))
        }
        if goldMix == 0 {
            goldMul.isHidden = true; goldGlow.isHidden = true
            for m in motes { m.isHidden = true }
        }
    }

    private func moteHome(_ i: Int) -> CGPoint {
        let left = i % 2 == 0
        let lo = left ? fisherBox.maxX + 4 : rightStart + 6
        let hi = left ? leftEnd - 6 : W - 50
        let span = max(1, hi - lo)
        return CGPoint(x: lo + span * CGFloat((i * 37) % 10) / 10, y: waterY + CGFloat((i * 5) % 7))
    }

    // MARK: Helpers

    private func finish() {
        mode = .idle
        event = nil
        clearNodes()
    }

    private func clear() {
        if event == .goldenHour { goldMix = min(goldMix, 0.5) }
        clearNodes()
    }

    private func clearNodes() {
        star.isHidden = true; starGlow.isHidden = true
        for s in trail { s.isHidden = true }
        cat.isHidden = true; catFish.isHidden = true
        gull.isHidden = true
        trailAcc = 0; sparkAcc = 0; catStep = 0
    }

    /// Clamp a point out of the (physically hidden) notch so reactions stay visible.
    private func visible(_ p: CGPoint) -> CGPoint {
        guard p.x > leftEnd - 2, p.x < rightStart + 2 else { return p }
        return CGPoint(x: p.x - leftEnd < rightStart - p.x ? leftEnd - 6 : rightStart + 6, y: p.y)
    }

    private func emit(_ p: CGPoint, v: CGVector, color: UInt32, life: Double, gravity: CGFloat, twinkle: Bool) {
        guard let n = pool.popLast() else { return }
        n.isHidden = false
        n.color = NSColor(hex: color)
        n.alpha = 1
        n.position = p
        live.append(P(node: n, v: v, life: life, maxLife: life, gravity: gravity, twinkle: twinkle))
    }

    private func burst(at p: CGPoint, colors: [UInt32], count: Int, speed: CGFloat, gravity: CGFloat, life: Double) {
        for i in 0..<count {
            let a = CGFloat(i) / CGFloat(count) * .pi * 2 + CGFloat.random(in: -0.3...0.3)
            let v = speed * CGFloat.random(in: 0.5...1.1)
            emit(p, v: CGVector(dx: cos(a) * v, dy: sin(a) * v * 0.7), color: colors[i % colors.count],
                 life: life * Double.random(in: 0.7...1.1), gravity: gravity, twinkle: false)
        }
    }

    private func updateParticles(_ dt: Double) {
        guard !live.isEmpty else { return }
        var i = 0
        while i < live.count {
            live[i].life -= dt
            if live[i].life <= 0 {
                live[i].node.isHidden = true
                pool.append(live[i].node)
                live.swapAt(i, live.count - 1)
                live.removeLast()
                continue
            }
            live[i].v.dy -= live[i].gravity * CGFloat(dt)
            live[i].v.dx *= CGFloat(1 - min(0.9, dt * 1.2))
            live[i].node.position.x += live[i].v.dx * CGFloat(dt)
            live[i].node.position.y += live[i].v.dy * CGFloat(dt)
            let fade = CGFloat(live[i].life / live[i].maxLife)
            live[i].node.alpha = live[i].twinkle ? fade * (Int(live[i].life * 14) % 3 == 0 ? 0.35 : 1) : fade
            i += 1
        }
    }

    // MARK: Pixel art

    static func tex(_ rows: [String], _ pal: [Character: UInt32]) -> SKTexture {
        let h = rows.count, w = rows.map(\.count).max() ?? 1
        var data = [UInt8](repeating: 0, count: w * h * 4)
        for (y, row) in rows.enumerated() {
            for (x, ch) in row.enumerated() {
                guard let hex = pal[ch] else { continue }
                let i = (y * w + x) * 4
                data[i] = UInt8((hex >> 16) & 0xFF); data[i + 1] = UInt8((hex >> 8) & 0xFF)
                data[i + 2] = UInt8(hex & 0xFF); data[i + 3] = 255
            }
        }
        let image: CGImage = data.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.makeImage()!
        }
        let t = SKTexture(cgImage: image)
        t.filteringMode = .nearest
        return t
    }

    static let starPal: [Character: UInt32] = ["W": 0xFFFFFF, "w": 0xFFF1C2]
    static let starGrid = [".w.", "wWw", ".w."]

    // Ginger tabby, facing left. k fur, s stripe, e eye, n nose, t tail.
    static let catPal: [Character: UInt32] = ["k": 0xE08A3C, "s": 0xA8582A, "e": 0x9BFF6A, "n": 0xFF9DB0, "t": 0xC97630]
    static let catWalkA = [
        ".k.k........",
        ".kkk.......t",
        "ekek......t.",
        "nkkkkssskkt.",
        ".kkkkkkkkk..",
        ".k..k..k..k.",
    ]
    static let catWalkB = [
        ".k.k........",
        ".kkk.......t",
        "ekek......t.",
        "nkkkkssskkt.",
        ".kkkkkkkkk..",
        "..kk....kk..",
    ]
    static let catSneak = [
        "............",
        "............",
        ".k.k........",
        "ekek.ksssk.t",
        "nkkkkkkkkkkt",
        ".kk..k..kk..",
    ]
    static let catLeapGrid = [
        "k.k........t",
        "kkk.......t.",
        "ekek.....t..",
        "nkkkkssskk..",
        ".kkkkkkkkk..",
        "k...k..k...k",
    ]
    static let fishPal: [Character: UInt32] = ["b": 0x9CC3E6, "e": 0x06111D, "f": 0x6FA3D0]
    static let fishGrid = [".bbb.f", "ebbbbf", ".bbb.f"]

    // Gull, facing left. h head, e eye, y beak, w body, g wing grey, t tail tip.
    static let gullPal: [Character: UInt32] = ["h": 0xFFFFFF, "e": 0x1A1A1A, "y": 0xF2A33A, "w": 0xEEF2F5, "g": 0x9AA6B2, "t": 0x4A525A]
    static let gullUpGrid = [
        "....gg....",
        "...ggg....",
        ".hwwwwwwt.",
        "yewwwww...",
        "..........",
    ]
    static let gullDownGrid = [
        "..........",
        ".hwwwwwwt.",
        "yewwgww...",
        "...ggg....",
        "....gg....",
    ]
}
