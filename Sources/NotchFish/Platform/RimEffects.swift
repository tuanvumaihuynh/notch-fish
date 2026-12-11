import AppKit
import QuartzCore

/// Decorative layers drawn around the island's edge: skin-tier rim, Lucky Bite marquee, world-event tint,
/// Big Catch flash and the music-beat breath. All of them sit *below* the black island layer, so only the
/// outer half of each stroke plus its glow shows — the rim seems to light the menu bar from behind.
///
/// Every path-carrying layer is listed in `shapeLayers`; NotchController morphs them together with the island.
final class RimEffects {
    let container = CALayer()

    private let tierLayer = CAShapeLayer()       // steady per-tier stroke + glow
    private let shimmer = CAGradientLayer()      // epic/legendary: light sweeping around the rim
    private let shimmerMask = CAShapeLayer()
    private let rainbowBox = CALayer()           // mythic: rotating conic rainbow, masked to the stroke
    private let rainbow = CAGradientLayer()
    private let rainbowMask = CAShapeLayer()
    private let glint = CALayer()                // mythic: tiny gold bell glint
    private let eventLayer = CAShapeLayer()      // world event tint
    private let marquee = CAShapeLayer()         // Lucky Bite: golden dashes running around the rim
    private let beatLayer = CAShapeLayer()       // breathes with the music
    private let flashLayer = CAShapeLayer()      // Big Catch flash

    var shapeLayers: [CAShapeLayer] {
        [tierLayer, shimmerMask, rainbowMask, eventLayer, marquee, beatLayer, flashLayer]
    }

    private var tier: Rarity = .common
    private var lucky = false
    private var event: WorldEvent?
    private var beatTimer: Timer?
    private var beatFast = false
    private var glintTimer: Timer?
    private(set) var active = false
    private var cx: CGFloat = 0
    private var top: CGFloat = 0
    private var ear: CGFloat = 6

    init() {
        for l in [tierLayer, eventLayer, marquee, beatLayer, flashLayer] {
            l.fillColor = nil
            l.shadowOffset = .zero
            l.lineJoin = .round
            l.opacity = 0
            l.actions = ["opacity": NSNull(), "path": NSNull(), "strokeColor": NSNull(), "shadowRadius": NSNull()]
        }
        for m in [shimmerMask, rainbowMask] {
            m.fillColor = nil
            m.strokeColor = NSColor.white.cgColor
            m.lineWidth = 3
            m.lineJoin = .round
        }

        // Epic / legendary shimmer: a narrow bright band sweeping left → right.
        shimmer.startPoint = CGPoint(x: 0, y: 0.5)
        shimmer.endPoint = CGPoint(x: 1, y: 0.5)
        shimmer.colors = [NSColor.clear.cgColor, NSColor.white.withAlphaComponent(0.95).cgColor, NSColor.clear.cgColor]
        shimmer.locations = [-0.2, -0.1, 0]
        shimmer.mask = shimmerMask
        shimmer.opacity = 0

        // Mythic rainbow: an oversized conic gradient that spins inside a stroke-shaped mask.
        rainbow.type = .conic
        rainbow.startPoint = CGPoint(x: 0.5, y: 0.5)
        rainbow.endPoint = CGPoint(x: 0.5, y: 0)
        rainbow.colors = [0xFF4F9A, 0xFFB627, 0xFFF35C, 0x5BD46A, 0x4DD8FF, 0x7B6BFF, 0xFF4F9A].map { NSColor(hex: $0).cgColor }
        rainbowBox.mask = rainbowMask
        rainbowBox.addSublayer(rainbow)
        rainbowBox.opacity = 0
        rainbowBox.shadowColor = NSColor(hex: 0xFF8AD8).cgColor
        rainbowBox.shadowRadius = 8
        rainbowBox.shadowOpacity = 0.0

        glint.contents = Self.sparkleImage(color: 0xFFE27A)
        glint.magnificationFilter = .nearest
        glint.bounds = CGRect(x: 0, y: 0, width: 14, height: 14)
        glint.opacity = 0

        marquee.lineWidth = 3
        marquee.strokeColor = NSColor(hex: 0xFFD45C).cgColor
        marquee.lineDashPattern = [7, 6]
        marquee.lineCap = .round
        marquee.shadowColor = NSColor(hex: 0xFFB627).cgColor
        marquee.shadowRadius = 6
        marquee.shadowOpacity = 0.9

        eventLayer.lineWidth = 3
        eventLayer.shadowRadius = 14
        eventLayer.shadowOpacity = 1

        beatLayer.lineWidth = 2.5
        beatLayer.shadowRadius = 9
        beatLayer.shadowOpacity = 1

        flashLayer.lineWidth = 5
        flashLayer.strokeColor = NSColor.white.cgColor
        flashLayer.shadowColor = NSColor.white.cgColor
        flashLayer.shadowRadius = 18
        flashLayer.shadowOpacity = 1

        for l in [tierLayer, shimmer, rainbowBox, eventLayer, beatLayer, marquee, flashLayer] as [CALayer] {
            container.addSublayer(l)
        }
        container.addSublayer(glint)
    }

    deinit { beatTimer?.invalidate(); glintTimer?.invalidate() }

    // MARK: Geometry

    func layout(bounds: CGRect, path: CGPath, cx: CGFloat, top: CGFloat, ear: CGFloat) {
        self.cx = cx; self.top = top; self.ear = ear
        CATransaction.begin(); CATransaction.setDisableActions(true)
        container.frame = bounds
        for l in shapeLayers {
            l.removeAnimation(forKey: "morph")
            l.frame = bounds
            l.path = path
        }
        shimmer.frame = bounds
        rainbowBox.frame = bounds
        let d = hypot(bounds.width, bounds.height) * 1.1
        rainbow.bounds = CGRect(x: 0, y: 0, width: d, height: d)
        rainbow.position = CGPoint(x: bounds.midX, y: bounds.maxY - 20)
        CATransaction.commit()
    }

    // MARK: State

    /// The strip is on screen: run the ambient animations. Off: drop them (and the beat timer).
    func setActive(_ on: Bool) {
        guard on != active else { return }
        active = on
        if on { applyTier(); applyEvent(); setLucky(lucky, force: true); scheduleBeat(fast: false) }
        else {
            beatTimer?.invalidate(); beatTimer = nil
            glintTimer?.invalidate(); glintTimer = nil
            for l in [tierLayer, shimmer, rainbow, rainbowBox, marquee, eventLayer, beatLayer, glint] as [CALayer] {
                l.removeAllAnimations()
            }
        }
    }

    func setSkin(_ id: String) {
        tier = Skins.all.first { $0.id == id }?.tier ?? .common
        if active { applyTier() }
    }

    private func applyTier() {
        tierLayer.removeAllAnimations()
        shimmer.removeAllAnimations()
        rainbow.removeAllAnimations()
        rainbowBox.removeAllAnimations()
        glintTimer?.invalidate(); glintTimer = nil
        shimmer.opacity = 0
        rainbowBox.opacity = 0
        let c = tier.nsColor

        switch tier {
        case .common:
            // Barely-there hairline so the island reads as an object, not a hole.
            tierLayer.strokeColor = NSColor.white.withAlphaComponent(0.16).cgColor
            tierLayer.lineWidth = 1.5
            tierLayer.shadowOpacity = 0
            tierLayer.opacity = 1
        case .uncommon, .rare:
            tierLayer.strokeColor = c.withAlphaComponent(0.75).cgColor
            tierLayer.lineWidth = 2
            tierLayer.shadowColor = c.cgColor
            tierLayer.shadowRadius = tier == .rare ? 8 : 5
            tierLayer.shadowOpacity = tier == .rare ? 0.8 : 0.5
            tierLayer.opacity = tier == .rare ? 0.75 : 0.55
        case .epic, .legendary:
            tierLayer.strokeColor = c.withAlphaComponent(0.85).cgColor
            tierLayer.lineWidth = 2
            tierLayer.shadowColor = c.cgColor
            tierLayer.shadowRadius = 9
            tierLayer.shadowOpacity = 0.85
            tierLayer.opacity = 0.7
            if tier == .legendary {
                let p = CABasicAnimation(keyPath: "opacity")
                p.fromValue = 0.45; p.toValue = 1
                p.duration = 1.6; p.autoreverses = true; p.repeatCount = .infinity
                p.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                tierLayer.add(p, forKey: "pulse")
                let r = CABasicAnimation(keyPath: "shadowRadius")
                r.fromValue = 6; r.toValue = 14
                r.duration = 1.6; r.autoreverses = true; r.repeatCount = .infinity
                r.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                tierLayer.add(r, forKey: "pulseR")
            }
            shimmer.opacity = 1
            let s = CABasicAnimation(keyPath: "locations")
            s.fromValue = [-0.25, -0.12, 0]
            s.toValue = [1.0, 1.12, 1.25]
            s.duration = tier == .legendary ? 2.2 : 2.8
            s.beginTime = 0
            let g = CAAnimationGroup()
            g.animations = [s]
            g.duration = tier == .legendary ? 5 : 7   // sweep, then rest
            g.repeatCount = .infinity
            shimmer.add(g, forKey: "sweep")
        case .mythic:
            tierLayer.strokeColor = NSColor(hex: 0xFFE27A).withAlphaComponent(0.4).cgColor
            tierLayer.lineWidth = 1.5
            tierLayer.shadowColor = NSColor(hex: 0xFF8AD8).cgColor
            tierLayer.shadowRadius = 12
            tierLayer.shadowOpacity = 0.9
            tierLayer.opacity = 1
            rainbowBox.opacity = 1
            let spin = CABasicAnimation(keyPath: "transform.rotation.z")
            spin.fromValue = 0
            spin.toValue = -2 * Double.pi
            spin.duration = 6
            spin.repeatCount = .infinity
            rainbow.add(spin, forKey: "spin")
            glintTimer = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in self?.bellGlint() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in self?.bellGlint() }
        }
    }

    /// A tiny four-point star twinkles on the right ear, like light catching Doraemon's bell.
    private func bellGlint() {
        guard active, tier == .mythic else { return }
        CATransaction.begin(); CATransaction.setDisableActions(true)
        glint.position = CGPoint(x: cx + (tierLayer.path?.boundingBox.width ?? 400) / 2 - ear - 4, y: top - 6)
        CATransaction.commit()
        let a = CAKeyframeAnimation(keyPath: "opacity")
        a.values = [0, 1, 1, 0]
        a.keyTimes = [0, 0.2, 0.5, 1]
        let s = CAKeyframeAnimation(keyPath: "transform.scale")
        s.values = [0.2, 1.4, 0.9, 0.2]
        s.keyTimes = [0, 0.25, 0.6, 1]
        let r = CABasicAnimation(keyPath: "transform.rotation.z")
        r.fromValue = 0; r.toValue = Double.pi / 2
        let g = CAAnimationGroup()
        g.animations = [a, s, r]
        g.duration = 0.9
        glint.add(g, forKey: "glint")
    }

    func setLucky(_ on: Bool, force: Bool = false) {
        guard force || on != lucky else { return }
        lucky = on
        guard active else { return }
        marquee.removeAllAnimations()
        if on {
            marquee.opacity = 1
            let a = CABasicAnimation(keyPath: "lineDashPhase")
            a.fromValue = 0
            a.toValue = -26
            a.duration = 0.55
            a.repeatCount = .infinity
            marquee.add(a, forKey: "march")
            let f = CABasicAnimation(keyPath: "opacity")
            f.fromValue = 0; f.toValue = 1; f.duration = 0.25
            marquee.add(f, forKey: "in")
        } else if marquee.opacity > 0 {
            let f = CABasicAnimation(keyPath: "opacity")
            f.fromValue = 1; f.toValue = 0; f.duration = 0.35
            marquee.opacity = 0
            marquee.add(f, forKey: "out")
        }
    }

    func setEvent(_ e: WorldEvent?) {
        event = e
        if active { applyEvent() }
    }

    private func applyEvent() {
        eventLayer.removeAllAnimations()
        guard let e = event else {
            if eventLayer.opacity > 0 {
                let f = CABasicAnimation(keyPath: "opacity")
                f.fromValue = eventLayer.opacity; f.toValue = 0; f.duration = 0.8
                eventLayer.opacity = 0
                eventLayer.add(f, forKey: "out")
            }
            return
        }
        let color = Self.tint(e)
        let (lo, hi, period): (Float, Float, Double) = {
            switch e {
            case .goldenHour: return (0.55, 0.9, 3.2)    // warm, slow
            case .shootingStar: return (0.0, 0.75, 0.9)  // twinkly: "tap me"
            case .catThief: return (0.1, 0.8, 0.6)       // urgent
            case .seagull: return (0.0, 0.6, 1.0)
            }
        }()
        eventLayer.strokeColor = NSColor(hex: color).withAlphaComponent(0.9).cgColor
        eventLayer.shadowColor = NSColor(hex: color).cgColor
        eventLayer.opacity = (lo + hi) / 2
        let a = CABasicAnimation(keyPath: "opacity")
        a.fromValue = lo; a.toValue = hi
        a.duration = period; a.autoreverses = true; a.repeatCount = .infinity
        a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        eventLayer.add(a, forKey: "breathe")
    }

    static func tint(_ e: WorldEvent) -> UInt32 {
        switch e {
        case .goldenHour: return 0xFFAE42
        case .shootingStar: return 0x9FD8FF
        case .catThief: return 0xC08BFF
        case .seagull: return 0xF2F6FF
        }
    }

    /// One-shot rim flash (Big Catch / tapped event), in a given colour.
    func flash(_ color: NSColor, strength: Float = 1) {
        flashLayer.strokeColor = color.blended(withFraction: 0.35, of: .white)?.cgColor ?? color.cgColor
        flashLayer.shadowColor = color.cgColor
        let a = CAKeyframeAnimation(keyPath: "opacity")
        a.values = [0, strength, strength * 0.5, strength * 0.8, 0]
        a.keyTimes = [0, 0.08, 0.3, 0.42, 1]
        a.duration = 0.9
        flashLayer.add(a, forKey: "flash")
    }

    // MARK: Music beat

    /// 15 Hz while music plays (and the strip is visible); otherwise a lazy 1.5 s check for music starting.
    private func scheduleBeat(fast: Bool) {
        beatTimer?.invalidate()
        beatFast = fast
        let t = Timer(timeInterval: fast ? 1.0 / 15.0 : 1.5, repeats: true) { [weak self] _ in self?.beatTick() }
        RunLoop.main.add(t, forMode: .common)
        beatTimer = t
        if !fast { beatLayer.opacity = 0 }
    }

    private func beatTick() {
        guard active else { return }
        let sync = MusicSync.shared
        let playing = sync.isPlaying && AppSettings.shared.soundOn
        if playing != beatFast { scheduleBeat(fast: playing); if !playing { return } }
        guard playing else { return }
        let pulse = min(1, max(0, sync.beatPulse))
        let tint: NSColor = event == .goldenHour ? NSColor(hex: 0xFFAE42)
            : (tier == .common ? NSColor(hex: 0x9FD8FF) : tier.nsColor)
        CATransaction.begin(); CATransaction.setDisableActions(true)
        beatLayer.strokeColor = tint.withAlphaComponent(0.8).cgColor
        beatLayer.shadowColor = tint.cgColor
        beatLayer.opacity = Float(0.08 + 0.5 * pulse)
        beatLayer.shadowRadius = 5 + 7 * pulse
        CATransaction.commit()
    }

    // MARK: Art

    private static func sparkleImage(color: UInt32) -> CGImage? {
        // 7×7 pixel four-point star.
        let rows = ["...x...", "...x...", "..xox..", "xxoooxx", "..xox..", "...x...", "...x..."]
        let n = 7
        guard let ctx = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        for (y, row) in rows.enumerated() {
            for (x, ch) in row.enumerated() where ch != "." {
                ctx.setFillColor(ch == "o" ? NSColor.white.cgColor : NSColor(hex: color).cgColor)
                ctx.fill(CGRect(x: x, y: n - 1 - y, width: 1, height: 1))
            }
        }
        return ctx.makeImage()
    }
}
