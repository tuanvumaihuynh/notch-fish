import AppKit
import QuartzCore
import SpriteKit

/// The Big Catch moment: the equipped character pops out of the notch with squash-and-stretch,
/// light rays spin behind it in the fish's rarity colour, confetti/coins burst, and the fish flips in.
/// Deliberately wordless — no captions, no numbers.
final class BigCatchView: NSView {
    private let rays = CAShapeLayer()
    private let raysBox = CALayer()
    private let raysMask = CAGradientLayer()
    private let halo = CAGradientLayer()
    private let charBox = CALayer()        // anchor at feet: squash/stretch pivot
    private let charLayer = CALayer()
    private let fishBox = CALayer()
    private let fishLayer = CALayer()
    private let confetti = CAEmitterLayer()
    var confettiLayer: CAEmitterLayer { confetti }
    private let sparkles = CAEmitterLayer()

    override var isFlipped: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true

        raysBox.addSublayer(rays)
        raysBox.mask = raysMask
        raysMask.type = .radial
        raysMask.startPoint = CGPoint(x: 0.5, y: 0.5)
        raysMask.endPoint = CGPoint(x: 1, y: 1)
        raysMask.colors = [NSColor.white.cgColor, NSColor.white.withAlphaComponent(0.5).cgColor, NSColor.clear.cgColor]
        raysMask.locations = [0, 0.35, 0.72]

        halo.type = .radial
        halo.startPoint = CGPoint(x: 0.5, y: 0.5)
        halo.endPoint = CGPoint(x: 1, y: 1)

        for l in [charLayer, fishLayer] {
            l.magnificationFilter = .nearest
            l.minificationFilter = .nearest
            l.contentsGravity = .resizeAspect
        }
        charBox.addSublayer(charLayer)
        fishBox.addSublayer(fishLayer)

        for l in [raysBox, halo, sparkles, charBox, fishBox, confetti] as [CALayer] { layer?.addSublayer(l) }
    }

    required init?(coder: NSCoder) { fatalError() }

    // MARK: Play

    /// Build and run the celebration. `skinID` picks the character art; the fish rarity drives the colours.
    func play(_ result: CatchResult, skinID: String, animated: Bool = true) {
        let b = bounds
        let rarity = result.species.rarity
        let color = result.lucky && rarity < .epic ? NSColor(hex: 0xFFC94D) : rarity.nsColor
        let mythic = rarity == .mythic
        let charSize = min(b.height - 18, 142)
        let charCenter = CGPoint(x: b.midX - 64, y: b.minY + 10 + charSize / 2)
        let fishCenter = CGPoint(x: b.midX + 108, y: b.midY + 4)

        CATransaction.begin(); CATransaction.setDisableActions(true)

        // Rays: 14 wedges around the character, faded out radially.
        let r = max(b.width, b.height) * 0.9
        raysBox.frame = CGRect(x: charCenter.x - r, y: charCenter.y - r, width: 2 * r, height: 2 * r)
        raysMask.frame = raysBox.bounds
        rays.frame = raysBox.bounds
        rays.path = Self.raysPath(center: CGPoint(x: r, y: r), radius: r, count: 14)
        rays.fillColor = color.withAlphaComponent(mythic ? 0.55 : 0.42).cgColor
        if mythic {
            // Rainbow rays: tint by hue-cycling animation below.
            rays.fillColor = NSColor(hex: 0xFF4F9A).withAlphaComponent(0.5).cgColor
        }

        halo.frame = CGRect(x: charCenter.x - charSize, y: charCenter.y - charSize, width: 2 * charSize, height: 2 * charSize)
        halo.colors = [color.withAlphaComponent(0.65).cgColor, color.withAlphaComponent(0.18).cgColor, NSColor.clear.cgColor]
        halo.locations = [0, 0.35, 0.7]

        // Character, feet-anchored so it squashes into the ground.
        charBox.anchorPoint = CGPoint(x: 0.5, y: 0)
        charBox.bounds = CGRect(x: 0, y: 0, width: charSize, height: charSize)
        charBox.position = CGPoint(x: charCenter.x, y: charCenter.y - charSize / 2)
        charLayer.frame = charBox.bounds
        charLayer.contents = Self.characterImage(skinID)

        // Fish sprite (8px-ish pixel art scaled up hard).
        let fishCG = Self.crisp(FishArt.texture(for: result.species).cgImage(), target: 120)
        let fishW: CGFloat = 92
        let fishH = fishW * CGFloat(fishCG.height) / CGFloat(max(1, fishCG.width))
        fishBox.bounds = CGRect(x: 0, y: 0, width: fishW, height: fishH)
        fishBox.position = fishCenter
        fishLayer.frame = fishBox.bounds
        fishLayer.contents = fishCG
        fishLayer.shadowColor = color.cgColor
        fishLayer.shadowRadius = 10
        fishLayer.shadowOpacity = 0.9
        fishLayer.shadowOffset = .zero
        var persp = CATransform3DIdentity
        persp.m34 = -1 / 400
        fishBox.sublayerTransform = persp

        // Emitters.
        let palette: [UInt32] = mythic
            ? [0xFF4F9A, 0xFFB627, 0xFFF35C, 0x5BD46A, 0x4DD8FF, 0x7B6BFF]
            : [color.hexValue, 0xFFFFFF, 0xFFD45C, color.blended(withFraction: 0.5, of: .white)?.hexValue ?? 0xFFFFFF]
        confetti.frame = b
        confetti.emitterPosition = CGPoint(x: charCenter.x + 20, y: charCenter.y + 10)
        confetti.emitterShape = .circle
        confetti.emitterSize = CGSize(width: 30, height: 30)
        confetti.renderMode = .unordered
        confetti.emitterCells = palette.enumerated().map { i, hex in Self.confettiCell(hex, seed: i) }
            + [Self.coinCell(rarity >= .legendary ? 9 : 5)]
        confetti.birthRate = animated ? 1 : 0

        sparkles.frame = b
        sparkles.emitterPosition = charCenter
        sparkles.emitterShape = .circle
        sparkles.emitterMode = .outline
        sparkles.emitterSize = CGSize(width: charSize * 1.1, height: charSize * 1.1)
        sparkles.emitterCells = [Self.sparkleCell(mythic ? 0xFFFFFF : color.blended(withFraction: 0.4, of: .white)?.hexValue ?? 0xFFFFFF,
                                                  rate: rarity >= .legendary ? 9 : 5)]
        sparkles.birthRate = animated ? 1 : 0

        CATransaction.commit()

        guard animated else { return }
        let now = CACurrentMediaTime()

        // Rays: grow in, spin forever (well, for the hold).
        let raysIn = CABasicAnimation(keyPath: "transform.scale")
        raysIn.fromValue = 0.2; raysIn.toValue = 1; raysIn.duration = 0.5
        raysIn.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 1.4, 0.4, 1)
        let spin = CABasicAnimation(keyPath: "transform.rotation.z")
        spin.fromValue = 0; spin.toValue = -2 * Double.pi; spin.duration = 9; spin.repeatCount = .infinity
        raysBox.add(raysIn, forKey: "in")
        raysBox.add(spin, forKey: "spin")
        if mythic {
            let hue = CAKeyframeAnimation(keyPath: "fillColor")
            hue.values = [0xFF4F9A, 0xFFB627, 0xFFF35C, 0x5BD46A, 0x4DD8FF, 0x7B6BFF, 0xFF4F9A]
                .map { NSColor(hex: $0).withAlphaComponent(0.5).cgColor }
            hue.duration = 2.4; hue.repeatCount = .infinity
            rays.add(hue, forKey: "hue")
        }

        let haloPulse = CABasicAnimation(keyPath: "opacity")
        haloPulse.fromValue = 0.6; haloPulse.toValue = 1; haloPulse.duration = 0.45
        haloPulse.autoreverses = true; haloPulse.repeatCount = .infinity
        halo.add(haloPulse, forKey: "pulse")

        // Character: pop out of the notch with squash & stretch, then a happy bounce.
        let sx = CAKeyframeAnimation(keyPath: "transform.scale.x")
        sx.values = [0.1, 0.7, 1.28, 0.88, 1.06, 0.98, 1]
        let sy = CAKeyframeAnimation(keyPath: "transform.scale.y")
        sy.values = [0.1, 1.35, 0.76, 1.12, 0.95, 1.02, 1]
        let ty = CAKeyframeAnimation(keyPath: "transform.translation.y")
        ty.values = [charSize * 0.6, 22, 0, 6, 0, 0, 0]
        for a in [sx, sy, ty] {
            a.keyTimes = [0, 0.22, 0.42, 0.6, 0.76, 0.9, 1]
            a.duration = 0.75
            a.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeOut), count: 6)
        }
        let pop = CAAnimationGroup()
        pop.animations = [sx, sy, ty]
        pop.duration = 0.75
        charBox.add(pop, forKey: "pop")
        let hop = CAKeyframeAnimation(keyPath: "transform")
        hop.values = [CATransform3DIdentity, CATransform3DMakeScale(1.04, 0.95, 1),
                      CATransform3DConcat(CATransform3DMakeScale(0.97, 1.05, 1), CATransform3DMakeTranslation(0, 8, 0)),
                      CATransform3DIdentity].map { NSValue(caTransform3D: $0) }
        hop.keyTimes = [0, 0.2, 0.55, 1]
        hop.duration = 0.62
        hop.beginTime = now + 0.85
        hop.repeatCount = 4
        charBox.add(hop, forKey: "hop")

        // Fish: flips in from the side with a spin, then bobs.
        let fin = CAKeyframeAnimation(keyPath: "transform")
        fin.values = [
            CATransform3DConcat(CATransform3DMakeRotation(.pi * 1.5, 0, 1, 0), CATransform3DMakeScale(0.2, 0.2, 1)),
            CATransform3DConcat(CATransform3DMakeRotation(.pi * 0.5, 0, 1, 0), CATransform3DMakeScale(1.2, 1.2, 1)),
            CATransform3DMakeScale(1.15, 1.15, 1),
            CATransform3DIdentity,
        ].map { NSValue(caTransform3D: $0) }
        fin.keyTimes = [0, 0.5, 0.8, 1]
        fin.duration = 0.6
        fin.beginTime = now + 0.32
        fin.fillMode = .backwards
        fishLayer.add(fin, forKey: "flip")
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 0; fade.toValue = 1; fade.duration = 0.2
        fade.beginTime = now + 0.32; fade.fillMode = .backwards
        fishLayer.add(fade, forKey: "fade")
        let bob = CABasicAnimation(keyPath: "transform.translation.y")
        bob.fromValue = -4; bob.toValue = 5; bob.duration = 0.7
        bob.autoreverses = true; bob.repeatCount = .infinity
        bob.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        bob.beginTime = now + 0.95
        fishBox.add(bob, forKey: "bob")
        let wiggle = CABasicAnimation(keyPath: "transform.rotation.z")
        wiggle.fromValue = -0.12; wiggle.toValue = 0.12; wiggle.duration = 0.35
        wiggle.autoreverses = true; wiggle.repeatCount = .infinity
        wiggle.beginTime = now + 0.95
        fishLayer.add(wiggle, forKey: "wiggle")

        // Confetti: one burst as the character lands, a second smaller one for epic+.
        confetti.beginTime = now
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) { [weak self] in self?.confetti.birthRate = 0 }
        if rarity >= .epic {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.3) { [weak self] in
                guard let self, self.superview != nil else { return }
                self.confetti.emitterPosition = fishCenter
                self.confetti.birthRate = 0.6
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in self?.confetti.birthRate = 0 }
            }
        }
    }

    /// Fade/shrink back into the notch, then remove.
    func dismiss(completion: @escaping () -> Void) {
        sparkles.birthRate = 0
        confetti.birthRate = 0
        let g = CAAnimationGroup()
        let o = CABasicAnimation(keyPath: "opacity"); o.toValue = 0
        let s = CABasicAnimation(keyPath: "transform.scale"); s.toValue = 0.85
        g.animations = [o, s]
        g.duration = 0.22
        g.fillMode = .forwards
        g.isRemovedOnCompletion = false
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in self?.removeFromSuperview(); completion() }
        for l in [raysBox, halo, charBox, fishBox] { l.add(g, forKey: "out") }
        CATransaction.commit()
    }

    // MARK: Art helpers

    static func characterImage(_ skinID: String) -> CGImage? {
        let ns = Assets.splash(skinID) ?? Assets.skinFrame(skinID, "pull") ?? Assets.skinFrame(skinID, "idle")
        if let ns, let cg = ns.cgImage(forProposedRect: nil, context: nil, hints: nil) { return crisp(cg) }
        return crisp(SkinArt.frames(skinID).pull.cgImage())
    }

    /// Integer nearest-neighbour upscale of tiny pixel art, so it stays crisp regardless of the layer filter.
    static func crisp(_ cg: CGImage, target: Int = 192) -> CGImage {
        let k = max(1, target / max(1, max(cg.width, cg.height)))
        guard k > 1, let ctx = CGContext(data: nil, width: cg.width * k, height: cg.height * k, bitsPerComponent: 8,
                                         bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return cg }
        ctx.interpolationQuality = .none
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width * k, height: cg.height * k))
        return ctx.makeImage() ?? cg
    }

    private static func raysPath(center c: CGPoint, radius r: CGFloat, count n: Int) -> CGPath {
        let p = CGMutablePath()
        let half = CGFloat.pi / CGFloat(n) * 0.45
        for i in 0..<n {
            let a = CGFloat(i) / CGFloat(n) * 2 * .pi
            p.move(to: c)
            p.addLine(to: CGPoint(x: c.x + r * cos(a - half), y: c.y + r * sin(a - half)))
            p.addLine(to: CGPoint(x: c.x + r * cos(a + half), y: c.y + r * sin(a + half)))
            p.closeSubpath()
        }
        return p
    }

    private static let pixelImage: CGImage? = {
        let ctx = CGContext(data: nil, width: 4, height: 2, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        ctx?.setFillColor(NSColor.white.cgColor)
        ctx?.fill(CGRect(x: 0, y: 0, width: 4, height: 2))
        return ctx?.makeImage()
    }()

    private static let starImage: CGImage? = {
        let rows = ["..x..", "..x..", "xxxxx", "..x..", "..x.."]
        let ctx = CGContext(data: nil, width: 5, height: 5, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        ctx?.setFillColor(NSColor.white.cgColor)
        for (y, row) in rows.enumerated() { for (x, ch) in row.enumerated() where ch == "x" {
            ctx?.fill(CGRect(x: x, y: 4 - y, width: 1, height: 1))
        } }
        return ctx?.makeImage()
    }()

    private static func confettiCell(_ hex: UInt32, seed: Int) -> CAEmitterCell {
        let c = CAEmitterCell()
        c.contents = pixelImage
        c.magnificationFilter = CALayerContentsFilter.nearest.rawValue
        c.color = NSColor(hex: hex).cgColor
        c.birthRate = 90
        c.lifetime = 2.6
        c.velocity = 260
        c.velocityRange = 110
        c.emissionLongitude = .pi / 2
        c.emissionRange = .pi * 0.42
        c.yAcceleration = -330
        c.scale = 1.4
        c.scaleRange = 0.5
        c.spin = seed.isMultiple(of: 2) ? 5 : -5
        c.spinRange = 6
        c.alphaSpeed = -0.35
        return c
    }

    private static func coinCell(_ rate: Float) -> CAEmitterCell {
        let c = CAEmitterCell()
        c.contents = FishArt.coin.cgImage()
        c.magnificationFilter = CALayerContentsFilter.nearest.rawValue
        c.birthRate = rate * 6
        c.lifetime = 2.4
        c.velocity = 230
        c.velocityRange = 70
        c.emissionLongitude = .pi / 2
        c.emissionRange = .pi * 0.35
        c.yAcceleration = -360
        c.scale = 2
        c.spin = 3
        c.spinRange = 4
        return c
    }

    private static func sparkleCell(_ hex: UInt32, rate: Float) -> CAEmitterCell {
        let c = CAEmitterCell()
        c.contents = starImage
        c.magnificationFilter = CALayerContentsFilter.nearest.rawValue
        c.color = NSColor(hex: hex).cgColor
        c.birthRate = rate
        c.lifetime = 0.9
        c.scale = 2
        c.scaleSpeed = -2
        c.alphaSpeed = -1
        c.velocity = 8
        return c
    }
}

#if DEBUG
extension BigCatchView {
    /// Static stand-in for the confetti/sparkle emitters (CALayer.render ignores emitters).
    func debugFreeze() {
        var rng = SystemRandomNumberGenerator()
        let cells = (confettiLayer.emitterCells ?? [])
        let origin = confettiLayer.emitterPosition
        for i in 0..<70 {
            let cell = cells[i % max(1, cells.count)]
            let l = CALayer()
            l.contents = cell.contents
            l.magnificationFilter = .nearest
            let coin = cell.color == nil
            let sz: CGFloat = coin ? 10 : CGFloat.random(in: 4...7, using: &rng)
            l.bounds = CGRect(x: 0, y: 0, width: sz, height: coin ? sz : sz / 2)
            if let c = cell.color { l.backgroundColor = c; l.contents = nil }
            let a = Double.random(in: 0.15...0.85, using: &rng) * .pi
            let d = CGFloat.random(in: 30...260, using: &rng)
            l.position = CGPoint(x: origin.x + cos(a) * d * 1.3, y: min(bounds.maxY - 4, origin.y + sin(a) * d * 0.35 - d * 0.25))
            l.setAffineTransform(CGAffineTransform(rotationAngle: .random(in: 0...3, using: &rng)))
            layer?.addSublayer(l)
        }
    }
}
#endif

private extension NSColor {
    var hexValue: UInt32 {
        guard let c = usingColorSpace(.sRGB) else { return 0xFFFFFF }
        return UInt32(c.redComponent * 255) << 16 | UInt32(c.greenComponent * 255) << 8 | UInt32(c.blueComponent * 255)
    }
}
