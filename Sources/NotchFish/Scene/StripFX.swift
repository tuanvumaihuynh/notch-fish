import SpriteKit
import AppKit

// Helpers for the notch strip: tiny pixel textures, music-reactive effects and ambient critters.
// Everything here is pooled and updated manually (no SKActions in the hot path).

// MARK: - Pixel textures

enum StripPixels {
    private static var cache: [String: SKTexture] = [:]

    static func texture(_ key: String, _ rows: [String], _ palette: [Character: UInt32]) -> SKTexture {
        if let t = cache[key] { return t }
        let h = rows.count, w = rows.map(\.count).max() ?? 1
        var data = [UInt8](repeating: 0, count: w * h * 4)
        for (y, row) in rows.enumerated() {
            for (x, ch) in row.enumerated() {
                guard let hex = palette[ch] else { continue }
                let i = (y * w + x) * 4
                data[i] = UInt8((hex >> 16) & 0xFF)
                data[i + 1] = UInt8((hex >> 8) & 0xFF)
                data[i + 2] = UInt8(hex & 0xFF)
                data[i + 3] = 255
            }
        }
        let image: CGImage = data.withUnsafeMutableBytes { buf in
            let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            return ctx.makeImage()!
        }
        let t = SKTexture(cgImage: image)
        t.filteringMode = .nearest
        cache[key] = t
        return t
    }

    static var note: SKTexture {
        texture("note", [
            "..nn",
            "..n.",
            "..n.",
            "nnn.",
            "nn..",
        ], ["n": 0xFFFFFF])
    }

    static func dragonfly(_ up: Bool) -> SKTexture {
        texture(up ? "dfly-a" : "dfly-b", up ? [
            ".w.w.",
            "bbbbe",
            ".....",
        ] : [
            ".....",
            "bbbbe",
            ".w.w.",
        ], ["b": 0x3FB7A6, "e": 0x0E2A2A, "w": 0xCFEFFF])
    }

    static func moth(_ up: Bool) -> SKTexture {
        texture(up ? "moth-a" : "moth-b", up ? [
            "m.m",
            ".b.",
            "m.m",
        ] : [
            "...",
            "mbm",
            ".m.",
        ], ["m": 0xE8DCC0, "b": 0x8A7B62])
    }

    static var moonDisk: SKTexture {
        texture("moon", [
            ".mm.",
            "mmmc",
            "mmmm",
            ".mm.",
        ], ["m": 0xFFF3C4, "c": 0xE6D49A])
    }
}

// MARK: - Music snapshot (read once per frame)

struct MusicSnap {
    var playing = false
    var style: AmbienceStyle?
    var beat: Double = 0
    var phase: Double = 0
    /// Sharp 1→0 pulse at each beat, scaled by energy.
    var pulse: Double = 0
    var energy: Double = 0
    var bpm: Double = 76

    static func read() -> MusicSnap {
        let ms = MusicSync.shared
        var s = MusicSnap()
        s.playing = ms.isPlaying
        s.style = ms.style
        s.bpm = ms.bpm
        guard s.playing else { return s }
        // Audio layer may not report an envelope yet — assume a comfortable level while audible.
        s.energy = ms.energy > 0.001 ? min(1, ms.energy) : 0.7
        if let p = ms.position?() {
            s.beat = max(0, p) * ms.bpm / 60
        }
        s.phase = s.beat - floor(s.beat)
        s.pulse = exp(-s.phase * 6) * s.energy
        return s
    }
}

// MARK: - Music-reactive effects

/// Layer of style-specific effects. Mix values crossfade over ~1.5s between lofi / rain / pond.
final class MusicFX {
    private(set) var lofiMix: Double = 0
    private(set) var rainMix: Double = 0
    private(set) var pondMix: Double = 0
    var active: Bool { lofiMix + rainMix + pondMix > 0.01 }

    // Rain
    private let tint = SKSpriteNode(color: NSColor(hex: 0x0A1830), size: .zero)
    private var drops: [SKSpriteNode] = []
    private var dropSpeed: [CGFloat] = []
    private var dropRipples: [SKSpriteNode] = []
    private var dropRippleT: [Double] = []
    private var nextDropRipple = 0

    // Lofi
    private var notes: [SKSpriteNode] = []
    private var noteT: [Double] = []
    private var noteSeed: [CGFloat] = []
    private var nextNote = 0
    private var lastBeatIndex = Int.min
    /// Set when a new beat starts this frame (index).
    private(set) var beatStarted: Int?

    // Pond
    private let moon = SKSpriteNode(texture: StripPixels.moonDisk)
    private let moonGlow = SKSpriteNode(texture: FishArt.glow(0xFFF1B8, size: 32))
    private var moonRefl: [SKSpriteNode] = []
    private var reeds: [SKSpriteNode] = []
    private var reedBase: [CGFloat] = []
    private var chirps: [SKSpriteNode] = []
    private var chirpT: [Double] = []
    private var nextChirp = 0

    private var size = CGSize.zero
    private var waterY: CGFloat = 10

    init(parent: SKNode) {
        tint.anchorPoint = .zero
        tint.alpha = 0
        tint.zPosition = 9.4
        parent.addChild(tint)

        for _ in 0..<48 {
            let d = SKSpriteNode(color: NSColor(hex: 0xB9D6F2), size: CGSize(width: 0.5, height: 3))
            d.alpha = 0
            d.isHidden = true
            d.zRotation = 0.28
            d.zPosition = 9.5
            parent.addChild(d)
            drops.append(d)
            dropSpeed.append(CGFloat.random(in: 120...170))
        }
        for _ in 0..<10 {
            let r = SKSpriteNode(color: NSColor(hex: 0xCFE6FF), size: CGSize(width: 2, height: 0.5))
            r.isHidden = true
            r.zPosition = 3.6
            parent.addChild(r)
            dropRipples.append(r)
            dropRippleT.append(1)
        }
        for _ in 0..<6 {
            let n = SKSpriteNode(texture: StripPixels.note)
            n.size = CGSize(width: 4 * 1.5, height: 5 * 1.5)
            n.isHidden = true
            n.zPosition = 9.2
            parent.addChild(n)
            notes.append(n)
            noteT.append(1)
            noteSeed.append(0)
        }
        moonGlow.blendMode = .add
        moonGlow.alpha = 0
        moonGlow.zPosition = 0.6
        parent.addChild(moonGlow)
        moon.size = CGSize(width: 4 * 1.5, height: 4 * 1.5)
        moon.alpha = 0
        moon.zPosition = 0.7
        parent.addChild(moon)
        for _ in 0..<4 {
            let r = SKSpriteNode(color: NSColor(hex: 0xFFF1B8), size: CGSize(width: 4, height: 0.5))
            r.alpha = 0
            r.zPosition = 3.4
            parent.addChild(r)
            moonRefl.append(r)
        }
        let reedColors: [UInt32] = [0x2F5A3A, 0x3B6B43, 0x284D33, 0x3B6B43, 0x2F5A3A, 0x284D33]
        for c in reedColors {
            let r = SKSpriteNode(color: NSColor(hex: c), size: CGSize(width: 1, height: 6))
            r.anchorPoint = CGPoint(x: 0.5, y: 0)
            r.zPosition = 4.2
            parent.addChild(r)
            reeds.append(r)
            reedBase.append(0)
        }
        for _ in 0..<10 {
            let c = SKSpriteNode(color: NSColor(hex: 0xE4FFB8), size: CGSize(width: 1, height: 1))
            c.isHidden = true
            c.zPosition = 9.3
            parent.addChild(c)
            chirps.append(c)
            chirpT.append(1)
        }
    }

    func layout(size: CGSize, waterY: CGFloat, leftEdge: CGFloat, rightStart: CGFloat, slotX: CGFloat) {
        self.size = size
        self.waterY = waterY
        tint.size = size
        for (i, d) in drops.enumerated() {
            d.position = CGPoint(x: CGFloat.random(in: 0...(size.width + 20)),
                                 y: waterY + CGFloat(i % 12) * (size.height - waterY) / 12)
        }
        // Moon sits in the right wing's sky, its reflection below on the water.
        let moonX = min(rightStart + 18, slotX - 28)
        moon.position = CGPoint(x: moonX.rounded(), y: (size.height - 7).rounded())
        moonGlow.size = CGSize(width: 22, height: 22)
        moonGlow.position = moon.position
        for (i, r) in moonRefl.enumerated() {
            r.size = CGSize(width: CGFloat(6 - i), height: 0.5)
            r.position = CGPoint(x: moonX, y: waterY - 2 - CGFloat(i) * 1.5)
        }
        // Reeds: three at the far left edge, three just right of the notch.
        let xs: [CGFloat] = [3, 5, 8, rightStart + 3, rightStart + 5.5, rightStart + 8]
        let hs: [CGFloat] = [6, 8, 5, 5, 7, 4]
        for (i, r) in reeds.enumerated() {
            r.size = CGSize(width: 1, height: hs[i])
            r.position = CGPoint(x: xs[i], y: waterY - 2)
            reedBase[i] = xs[i]
        }
    }

    /// Updates mixes and effects. `head` = a point just right of the fisher's head (for notes).
    func update(dt: Double, time: Double, music m: MusicSnap, head: CGPoint) {
        let rate = dt / 1.5
        func approach(_ v: inout Double, _ target: Double) {
            v += max(-rate, min(rate, target - v))
            if abs(v - target) < 0.001 { v = target }
        }
        approach(&lofiMix, m.playing && m.style == .lofi ? 1 : 0)
        approach(&rainMix, m.playing && m.style == .rain ? 1 : 0)
        approach(&pondMix, m.playing && m.style == .pond ? 1 : 0)

        beatStarted = nil
        if m.playing {
            let idx = Int(floor(m.beat))
            if idx != lastBeatIndex { lastBeatIndex = idx; beatStarted = idx }
        } else {
            lastBeatIndex = Int.min
        }

        updateReeds(time: time)
        updateRain(dt: dt, m: m)
        updateNotes(dt: dt, m: m, head: head)
        updatePond(dt: dt, time: time, m: m)
    }

    // MARK: Rain

    private func updateRain(dt: Double, m: MusicSnap) {
        tint.alpha = CGFloat(0.18 * rainMix)
        let want = Int((Double(drops.count) * rainMix * (0.45 + 0.55 * m.energy)).rounded())
        guard rainMix > 0.001 || drops.contains(where: { !$0.isHidden }) else { return }
        let H = size.height, W = size.width
        for i in drops.indices {
            let d = drops[i]
            if d.isHidden {
                if i < want {
                    d.isHidden = false
                    d.position = CGPoint(x: CGFloat.random(in: 0...(W + 20)), y: H + CGFloat.random(in: 0...12))
                }
                continue
            }
            d.position.y -= dropSpeed[i] * CGFloat(dt)
            d.position.x -= dropSpeed[i] * 0.28 * CGFloat(dt)
            d.alpha = CGFloat(0.22 + 0.25 * rainMix)
            if d.position.y < waterY - 1 {
                if Double.random(in: 0..<1) < 0.35 { dropRipple(at: d.position.x) }
                if i < want {
                    d.position = CGPoint(x: CGFloat.random(in: 0...(W + 20)), y: H + CGFloat.random(in: 0...6))
                } else {
                    d.isHidden = true
                }
            }
        }
        for i in dropRipples.indices where dropRippleT[i] < 1 {
            dropRippleT[i] = min(1, dropRippleT[i] + dt / 0.5)
            let k = CGFloat(dropRippleT[i])
            dropRipples[i].xScale = 1 + 2.5 * k
            dropRipples[i].alpha = 0.6 * (1 - k)
            if dropRippleT[i] >= 1 { dropRipples[i].isHidden = true }
        }
    }

    private func dropRipple(at x: CGFloat) {
        let i = nextDropRipple
        nextDropRipple = (nextDropRipple + 1) % dropRipples.count
        dropRippleT[i] = 0
        dropRipples[i].isHidden = false
        dropRipples[i].position = CGPoint(x: x, y: waterY - 1 - CGFloat(Int.random(in: 0...2)))
    }

    // MARK: Lofi notes

    private func updateNotes(dt: Double, m: MusicSnap, head: CGPoint) {
        if let b = beatStarted, lofiMix > 0.5, b % 8 == 0 {
            let i = nextNote
            nextNote = (nextNote + 1) % notes.count
            noteT[i] = 0
            noteSeed[i] = CGFloat.random(in: 0...6)
            notes[i].isHidden = false
            notes[i].position = head
            notes[i].color = (b / 8) % 2 == 0 ? NSColor(hex: 0xF3D58A) : NSColor(hex: 0xC9B8FF)
            notes[i].colorBlendFactor = 1
        }
        for i in notes.indices where !notes[i].isHidden {
            noteT[i] += dt / 2.4
            if noteT[i] >= 1 { notes[i].isHidden = true; continue }
            let k = CGFloat(noteT[i])
            notes[i].position.x += 7 * CGFloat(dt)
            notes[i].position.y = notes[i].position.y + 1.2 * CGFloat(dt)
                + CGFloat(sin(Double(k) * 9 + Double(noteSeed[i]))) * 0.04
            let fadeIn = min(1, k * 6), fadeOut = min(1, (1 - k) * 2.5)
            notes[i].alpha = 0.75 * fadeIn * fadeOut * CGFloat(max(lofiMix, 0.2))
        }
    }

    // MARK: Pond

    private func updateReeds(time: Double) {
        for (i, r) in reeds.enumerated() {
            r.zRotation = CGFloat(sin(time * (0.8 + Double(i) * 0.11) + Double(i))) * 0.08
        }
    }

    private func updatePond(dt: Double, time: Double, m: MusicSnap) {
        let a = CGFloat(pondMix)
        moon.alpha = 0.9 * a
        moonGlow.alpha = 0.3 * a
        for (i, r) in moonRefl.enumerated() {
            let s = max(0, sin(time * (1.7 + Double(i) * 0.5) + Double(i) * 1.3))
            r.alpha = a * CGFloat(0.15 + 0.45 * s)
            r.position.x = moon.position.x + CGFloat(sin(time * 0.9 + Double(i))) * 1.2
        }
        // Cricket chirps: a couple of tiny sparkles at the reed tops on each pulse.
        if let _ = beatStarted, pondMix > 0.4 {
            for _ in 0..<Int.random(in: 1...2) {
                let i = nextChirp
                nextChirp = (nextChirp + 1) % chirps.count
                let reed = reeds[Int.random(in: 0..<reeds.count)]
                chirpT[i] = 0
                chirps[i].isHidden = false
                chirps[i].position = CGPoint(x: reed.position.x + CGFloat.random(in: -1.5...1.5),
                                             y: reed.position.y + reed.size.height + CGFloat.random(in: 0...2))
            }
        }
        for i in chirps.indices where !chirps[i].isHidden {
            chirpT[i] += dt / 0.6
            if chirpT[i] >= 1 { chirps[i].isHidden = true; continue }
            chirps[i].position.y += 3 * CGFloat(dt)
            chirps[i].alpha = CGFloat(1 - chirpT[i]) * 0.9
        }
    }

    /// Firefly brightness for index `i` (0...1), synced to the slow pond pulse.
    func fireflySync(_ i: Int, beat: Double) -> Double {
        let f = beat + Double(i) * 0.18
        return exp(-(f - floor(f)) * 3.5)
    }
}

// MARK: - Critter (dragonfly by day, moth by night) landing on the rod tip

final class Critter {
    enum State { case away, arriving, resting, leaving }

    let node = SKSpriteNode()
    private(set) var state: State = .away
    private var t: Double = 0
    private var from = CGPoint.zero
    private var ctrl = CGPoint.zero
    private var restLeft: Double = 0
    private var cooldown = Double.random(in: 18...40)
    private var flapAcc: Double = 0
    private var flapUp = true
    private var night = false

    var isFlying: Bool { state == .arriving || state == .leaving }

    init(parent: SKNode) {
        node.zPosition = 8.5
        node.isHidden = true
        parent.addChild(node)
    }

    func scare() { if state == .arriving || state == .resting { leave(from: node.position) } }

    /// `tip` = current rod tip; `canLand` = calm moment (waiting phase, nothing flying).
    func update(dt: Double, time: Double, tip: CGPoint, night: Bool, canLand: Bool, sceneSize: CGSize) {
        switch state {
        case .away:
            guard canLand else { return }
            cooldown -= dt
            if cooldown <= 0 {
                self.night = night
                state = .arriving
                t = 0
                from = CGPoint(x: -6, y: sceneSize.height - CGFloat.random(in: 2...6))
                ctrl = CGPoint(x: tip.x * 0.5, y: sceneSize.height + 4)
                node.isHidden = false
                node.size = night ? CGSize(width: 4.5, height: 4.5) : CGSize(width: 7.5, height: 4.5)
            }
        case .arriving:
            if !canLand { leave(from: node.position); return }
            t = min(1, t + dt / 2.2)
            let k = smooth(t)
            let to = CGPoint(x: tip.x, y: min(tip.y + 1.5, sceneSize.height - 2.5))
            node.position = bezier(from, ctrl, to, k)
            node.position.y += CGFloat(sin(time * 9)) * 0.6 * CGFloat(1 - k)
            flap(dt: dt, fast: true)
            if t >= 1 { state = .resting; restLeft = Double.random(in: 5...10) }
        case .resting:
            if !canLand { leave(from: node.position); return }
            node.position = CGPoint(x: tip.x, y: min(tip.y + 1.5, sceneSize.height - 2.5))
            restLeft -= dt
            // Occasional lazy wing flick while perched.
            flapAcc += dt
            if flapAcc > (flapUp ? 0.25 : Double.random(in: 1.2...2.5)) { flapAcc = 0; flapUp.toggle(); setTex() }
            if restLeft <= 0 { leave(from: node.position) }
        case .leaving:
            t = min(1, t + dt / 1.6)
            let k = smooth(t)
            let to = CGPoint(x: sceneSize.width * 0.45, y: sceneSize.height + 10)
            node.position = bezier(from, ctrl, to, k)
            flap(dt: dt, fast: true)
            if t >= 1 {
                state = .away
                node.isHidden = true
                cooldown = Double.random(in: 25...60)
            }
        }
    }

    private func leave(from p: CGPoint) {
        state = .leaving
        t = 0
        from = p
        ctrl = CGPoint(x: p.x + 20, y: p.y + 6)
    }

    private func flap(dt: Double, fast: Bool) {
        flapAcc += dt
        if flapAcc > 0.07 { flapAcc = 0; flapUp.toggle(); setTex() }
    }

    private func setTex() {
        let tex = night ? StripPixels.moth(flapUp) : StripPixels.dragonfly(flapUp)
        if node.texture !== tex { node.texture = tex }
    }

    private func smooth(_ t: Double) -> CGFloat { CGFloat(t * t * (3 - 2 * t)) }
    private func bezier(_ a: CGPoint, _ c: CGPoint, _ b: CGPoint, _ k: CGFloat) -> CGPoint {
        let u = 1 - k
        return CGPoint(x: u * u * a.x + 2 * u * k * c.x + k * k * b.x, y: u * u * a.y + 2 * u * k * c.y + k * k * b.y)
    }
}
