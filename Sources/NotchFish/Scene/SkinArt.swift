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
    static let canvas = CGSize(width: 16, height: 16)

    /// Frames for a skin id (falls back to the default angler). Cached.
    static func frames(_ skinID: String) -> SkinFrames {
        // STUB: default fisher only — replaced by the skin-art agent.
        let idle = FishArt.fisher(pulling: false)
        let pull = FishArt.fisher(pulling: true)
        return SkinFrames(idle: [idle], blink: idle, pull: pull, nod: idle, fidgets: [], rodHand: CGPoint(x: 12, y: 9))
    }

    /// Preview image for the Wardrobe (frame index wraps over idle+fidgets sequence). Crisp pixels: draw with .interpolation(.none).
    static func previewFrames(_ skinID: String) -> [NSImage] {
        let f = frames(skinID)
        return (f.idle + f.fidgets.flatMap { $0 } + [f.pull]).map { t in
            let cg = t.cgImage()
            return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        }
    }
}
