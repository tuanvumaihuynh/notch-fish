import SpriteKit
import AppKit

/// One AI-art fisher frame, prepared for the strip.
/// Pixel coordinates are y-up from the bottom-left of the 64×64 canvas.
struct ArtFrame {
    let texture: SKTexture
    /// Painted rod tip (pixel centre), auto-detected.
    let tip: CGPoint
    /// Bounding box of the opaque pixels after the painted line was removed.
    let content: CGRect
    let pixels: CGSize
}

struct ArtFrames {
    let idle: [ArtFrame]          // idle, idle_b
    let pull: ArtFrame
    let fidget: ArtFrame?
    var all: [ArtFrame] { idle + [pull] + (fidget.map { [$0] } ?? []) }
}

/// Turns Gemini sprite frames (character + dock + rod + a painted line/bait) into strip-ready frames:
/// finds the painted rod tip and erases the painted line + bait so the scene can attach its own live
/// fishing line from that tip to the bobber near the notch. Computed once per skin, cached.
enum ArtSkin {
    private static var cache: [String: ArtFrames] = [:]
    private static var missing: Set<String> = []

    static func frames(_ skinID: String) -> ArtFrames? {
        if let c = cache[skinID] { return c }
        if missing.contains(skinID) { return nil }
        guard let idleImg = Assets.skinFrame(skinID, "idle"), let idle = prepare(idleImg) else {
            missing.insert(skinID)
            return nil
        }
        let idleB = Assets.skinFrame(skinID, "idle_b").flatMap(prepare)
        let pull = Assets.skinFrame(skinID, "pull").flatMap(prepare)
        let fidget = Assets.skinFrame(skinID, "fidget").flatMap(prepare)
        let f = ArtFrames(idle: [idle] + (idleB.map { [$0] } ?? []), pull: pull ?? idle, fidget: fidget)
        cache[skinID] = f
        return f
    }

    /// Analyse + clean one frame. Exposed for tooling.
    static func prepare(_ img: NSImage) -> ArtFrame? {
        // Native pixels (the PNGs are 64×64; never let AppKit resample them).
        guard let src = img.representations.compactMap({ $0 as? NSBitmapImageRep }).first?.cgImage
                ?? img.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let w = src.width, h = src.height
        guard w > 4, h > 4 else { return nil }
        var buf = [UInt8](repeating: 0, count: w * h * 4)
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let info = CGImageAlphaInfo.premultipliedLast.rawValue
        buf.withUnsafeMutableBytes { b in
            let ctx = CGContext(data: b.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                bytesPerRow: w * 4, space: space, bitmapInfo: info)!
            ctx.draw(src, in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        // Row 0 of `buf` is the TOP of the image (CGContext memory is top-down for drawing at origin).
        @inline(__always) func opaque(_ x: Int, _ y: Int) -> Bool {
            x >= 0 && y >= 0 && x < w && y < h && buf[(y * w + x) * 4 + 3] >= 24
        }
        // 1. "Thick" pixels: ≥3 opaque 8-neighbours. A 1px painted line has ≤2.
        var thick = [Bool](repeating: false, count: w * h)
        for y in 0..<h { for x in 0..<w where opaque(x, y) {
            var n = 0
            for dy in -1...1 { for dx in -1...1 where (dx != 0 || dy != 0) && opaque(x + dx, y + dy) { n += 1 } }
            thick[y * w + x] = n >= 3
        } }
        // 2. Connected components of thick pixels (8-connected).
        var label = [Int](repeating: -1, count: w * h)
        var sizes: [Int] = []
        var minXs: [Int] = []
        var stack: [Int] = []
        for i in 0..<(w * h) where thick[i] && label[i] < 0 {
            let id = sizes.count
            var count = 0, minX = w
            label[i] = id
            stack.append(i)
            while let j = stack.popLast() {
                count += 1
                let x = j % w, y = j / w
                minX = min(minX, x)
                for dy in -1...1 { for dx in -1...1 {
                    let nx = x + dx, ny = y + dy
                    guard nx >= 0, ny >= 0, nx < w, ny < h else { continue }
                    let k = ny * w + nx
                    if thick[k] && label[k] < 0 { label[k] = id; stack.append(k) }
                } }
            }
            sizes.append(count)
            minXs.append(minX)
        }
        guard let main = sizes.indices.max(by: { sizes[$0] < sizes[$1] }) else { return nil }
        // 3. Rod tip = the main body's most up-and-right pixel (rods point up-right).
        var best = Int.min, tipX = 0, tipY = 0
        for y in 0..<h { for x in 0..<w where label[y * w + x] == main {
            let score = x * 10 - y * 3
            if score > best || (score == best && y < tipY) { best = score; tipX = x; tipY = y }
        } }
        // 4. Keep the main body + any thick detail that reaches into the body area; drop components that
        //    live entirely in the line/bait column right of the rod (paper "0", float, sinker).
        var keepComp = [Bool](repeating: false, count: sizes.count)
        for c in sizes.indices { keepComp[c] = c == main || minXs[c] < tipX - 8 }
        var keep = [Bool](repeating: false, count: w * h)
        for i in 0..<(w * h) where label[i] >= 0 && keepComp[label[i]] { keep[i] = true }
        // Thin pixels survive only when touching kept thick ones (outlines, glints) — the line is cut.
        var finalKeep = keep
        for y in 0..<h { for x in 0..<w where opaque(x, y) && !thick[y * w + x] {
            var touches = false
            for dy in -1...1 { for dx in -1...1 {
                let nx = x + dx, ny = y + dy
                if nx >= 0, ny >= 0, nx < w, ny < h, keep[ny * w + nx] { touches = true }
            } }
            // Never keep line pixels hanging below/right of the tip.
            if touches && !(y > tipY + 1 && x >= tipX - 1) && !(x > tipX + 1) { finalKeep[y * w + x] = true }
        } }
        var minX = w, maxX = -1, minY = h, maxY = -1
        for y in 0..<h { for x in 0..<w {
            let i = y * w + x
            if finalKeep[i] {
                minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
            } else {
                buf[i * 4] = 0; buf[i * 4 + 1] = 0; buf[i * 4 + 2] = 0; buf[i * 4 + 3] = 0
            }
        } }
        guard maxX >= minX else { return nil }
        let cleaned: CGImage? = buf.withUnsafeMutableBytes { b in
            CGContext(data: b.baseAddress, width: w, height: h, bitsPerComponent: 8,
                      bytesPerRow: w * 4, space: space, bitmapInfo: info)?.makeImage()
        }
        guard let cleaned else { return nil }
        let t = SKTexture(cgImage: cleaned)
        t.filteringMode = .nearest
        // Flip to y-up pixel space.
        return ArtFrame(texture: t,
                        tip: CGPoint(x: CGFloat(tipX) + 0.5, y: CGFloat(h - tipY) - 0.5),
                        content: CGRect(x: minX, y: h - 1 - maxY, width: maxX - minX + 1, height: maxY - minY + 1),
                        pixels: CGSize(width: w, height: h))
    }
}
