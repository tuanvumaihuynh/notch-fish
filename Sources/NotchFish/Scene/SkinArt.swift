import AppKit
import SpriteKit

// CONTRACT (owned by the SKIN-ART agent; Scene + UI depend on these signatures).
//
// Every skin provides pixel-art frames on a shared canvas so the strip scene can swap skins freely:
// canvas is `SkinArt.canvas` pixels (w×h), feet/seat at the bottom row, facing RIGHT (toward the water),
// `rodHand` = pixel coordinate (x from left, y from BOTTOM) where the rod is held.
struct SkinFrames {
    /// Breathing loop (2–4 frames), played slowly while waiting.
    let idle: [SKTexture]
    /// Eyes closed (blink) — same pose as idle[0].
    let blink: SKTexture
    /// Pulling the rod (hooking/lucky).
    let pull: SKTexture
    /// Nod-to-the-beat pose (head down a pixel or so).
    let nod: SKTexture
    /// Character-specific fidget animations (each 3–8 frames), played occasionally while waiting.
    let fidgets: [[SKTexture]]
    /// Where the rod is held, in canvas pixels (x from left, y from bottom).
    let rodHand: CGPoint
}

enum SkinArt {
    /// Shared canvas size in pixels for all skins.
    static let canvas = CGSize(width: 14, height: 14)

    /// All pixel grids: originals + FAN PACK. To remove the fan pack, delete Scene/Skins/FanSkinGrids.swift and
    /// Core/FanSkins.swift, and change this line to `SkinGrids.all`.
    static let grids: [String: SkinGrids.Def] = SkinGrids.all.merging(SkinGrids.fan) { a, _ in a }

    private static var cache: [String: SkinFrames] = [:]
    private static var imageCache: [String: [NSImage]] = [:]

    /// Frames for a skin id (falls back to the default angler). Cached.
    static func frames(_ skinID: String) -> SkinFrames {
        let id = grids[skinID] != nil ? skinID : Skins.defaultID
        if let f = cache[id] { return f }
        guard let def = grids[id] else {
            // Should never happen (default is always generated); keep the old 8×8 fisher as a safety net.
            let idle = FishArt.fisher(pulling: false)
            return SkinFrames(idle: [idle], blink: idle, pull: FishArt.fisher(pulling: true), nod: idle,
                              fidgets: [], rodHand: CGPoint(x: 12, y: 9))
        }
        let tex = { (g: [String]) in texture(g, def.palette) }
        let f = SkinFrames(idle: def.idle.map(tex), blink: tex(def.blink), pull: tex(def.pull), nod: tex(def.nod),
                           fidgets: def.fidgets.map { $0.map(tex) },
                           rodHand: CGPoint(x: def.rodHand.0, y: def.rodHand.1))
        cache[id] = f
        return f
    }

    /// Preview image for the Wardrobe (frame index wraps over idle+fidgets sequence). Crisp pixels: draw with .interpolation(.none).
    static func previewFrames(_ skinID: String) -> [NSImage] {
        if let imgs = imageCache[skinID] { return imgs }
        let f = frames(skinID)
        // A pleasant showcase loop: breathe, blink, each fidget, pull.
        var seq: [SKTexture] = f.idle + f.idle + [f.blink] + f.idle
        for fid in f.fidgets { seq += fid + f.idle }
        seq.append(f.pull)
        let imgs = seq.map { t -> NSImage in
            let cg = t.cgImage()
            return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        }
        imageCache[skinID] = imgs
        return imgs
    }

    // MARK: Grid → texture

    private static func texture(_ rows: [String], _ palette: [Character: UInt32]) -> SKTexture {
        let w = Int(canvas.width), h = Int(canvas.height)
        var data = [UInt8](repeating: 0, count: w * h * 4)
        for (y, row) in rows.prefix(h).enumerated() {
            for (x, ch) in row.prefix(w).enumerated() {
                guard ch != ".", let hex = palette[ch] else { continue }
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
        return t
    }
}
