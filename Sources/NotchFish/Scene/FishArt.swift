import AppKit
import SpriteKit

/// Procedural pixel art. Grids are top row first; sprites face RIGHT.
/// Palette chars: c = species color, a = accent, k = black, w = white, r = red, '.' = clear.
/// Fisher chars: h hat, s skin, o raincoat, l boots.
enum FishArt {
    static func grid(for shape: FishShape) -> [String] {
        switch shape {
        case .small: return [
            "....cc..",
            "a..cccc.",
            "aacccckc",
            "a..cccc.",
            "....cc..",
        ]
        case .round: return [
            "....aa....",
            "...cccc...",
            "a.cccccc..",
            "aacccccwk.",
            "aaccccccc.",
            "a.cacacc..",
            "...cccc...",
            "....aa....",
        ]
        case .long: return [
            "......aa......",
            "a..cccccccc...",
            "aacccccccccwk.",
            "aaccaaaaccccc.",
            "a..cccccccc...",
            "......a.......",
        ]
        case .flat: return [
            "....aa......",
            "...cccc.....",
            "..cccccccc..",
            "aacccccccwk.",
            "aacccccccccc",
            "..cccccccc..",
            "...cccc.....",
            "....aa......",
        ]
        case .eel: return [
            "..cc....cccc....",
            "cccccccccccccwk.",
            ".aaaacccccccccc.",
            "......aaaa......",
        ]
        case .shark: return [
            "........a.........",
            ".......aa.........",
            "a....cccccccc.....",
            "aa.cccccccccccc...",
            "aaacccccccccccwkc.",
            "aa.wwwwwwwwwwwwww.",
            "a....wwwwwwwww....",
            "......a...........",
        ]
        case .jelly: return [
            "..cccc..",
            ".cccccc.",
            "cckcckcc",
            "cccccccc",
            "a.a..a.a",
            "a.a..a.a",
            ".a.aa.a.",
            ".a.a..a.",
            "..a...a.",
        ]
        case .crab: return [
            "a........a",
            "aa.k..k.aa",
            ".acccccca.",
            "cccccccccc",
            ".cccccccc.",
            ".a.a..a.a.",
        ]
        case .clam: return [
            "..cccc..",
            ".cacaca.",
            "cacacaca",
            "cccccccc",
            ".aaaaaa.",
            "..cccc..",
        ]
        case .chest: return [
            ".cccccccc.",
            "cccccccccc",
            "aaaaaaaaaa",
            "ccccaacccc",
            "ccccaacccc",
            "cccccccccc",
            "aaaaaaaaaa",
            "cccccccccc",
        ]
        case .boot: return [
            "..cccc..",
            "..cccc..",
            "..cacc..",
            "..cccc..",
            "..cccc..",
            "..ccccc.",
            ".ccccccc",
            "aaaaaaaa",
        ]
        }
    }

    static let mimicGrid = [
        ".cccccccc.",
        "cccccccccc",
        "ckrkcckrkc",
        "wcwcwcwcwc",
        "..........",
        "wcwcwcwcwc",
        "aaaaaaaaaa",
        "cccccccccc",
    ]

    static let fisherIdle = [
        "...hhh..",
        "..hhhhhh",
        "...ssks.",
        "...ssss.",
        "..oooos.",
        ".ooooo..",
        "..oooo..",
        "..l..l..",
    ]
    static let fisherPull = [
        "..hhh...",
        ".hhhhhh.",
        "..ssks..",
        "..ssss..",
        ".ooooss.",
        "ooooo...",
        ".oooo...",
        "..l..l..",
    ]
    static let bobberGrid = [
        ".r.",
        "rrr",
        "www",
        ".w.",
    ]

    private static var cache: [String: SKTexture] = [:]

    static func texture(for s: Species) -> SKTexture {
        texture(shape: s.shape, color: s.color, accent: s.accent)
    }

    static func texture(shape: FishShape, color: UInt32, accent: UInt32) -> SKTexture {
        let key = "\(shape.rawValue)-\(color)-\(accent)"
        if let t = cache[key] { return t }
        let t = make(grid(for: shape), ["c": color, "a": accent, "k": 0x101018, "w": 0xF4F6FA, "r": 0xFF3B3B])
        cache[key] = t
        return t
    }

    /// Single-color silhouette (for swimming shadows / struggling fish).
    static func silhouette(_ shape: FishShape, color: UInt32) -> SKTexture {
        let key = "sil-\(shape.rawValue)-\(color)"
        if let t = cache[key] { return t }
        let t = make(grid(for: shape), ["c": color, "a": color, "k": color, "w": color, "r": color])
        cache[key] = t
        return t
    }

    static var mimic: SKTexture {
        if let t = cache["mimic"] { return t }
        let t = make(mimicGrid, ["c": 0x8B5A2B, "a": 0xFFD166, "k": 0x101018, "w": 0xF4F6FA, "r": 0xFF3B3B])
        cache["mimic"] = t
        return t
    }

    static func fisher(pulling: Bool) -> SKTexture {
        let key = pulling ? "fisher1" : "fisher0"
        if let t = cache[key] { return t }
        let t = make(pulling ? fisherPull : fisherIdle,
                     ["h": 0xF2C14E, "s": 0xF1C9A5, "k": 0x101018, "o": 0xE07A5F, "l": 0x3D405B])
        cache[key] = t
        return t
    }

    static var bobber: SKTexture {
        if let t = cache["bobber"] { return t }
        let t = make(bobberGrid, ["r": 0xFF4A4A, "w": 0xF4F6FA])
        cache["bobber"] = t
        return t
    }

    static let coinGrid = [
        ".yy.",
        "yYyy",
        "yyyy",
        ".yy.",
    ]

    /// Tiny pixel coin for the gold readout.
    static var coin: SKTexture {
        if let t = cache["coin"] { return t }
        let t = make(coinGrid, ["y": 0xE9B949, "Y": 0xFFF1B8])
        cache["coin"] = t
        return t
    }

    /// Soft radial glow (smooth, not pixel art). Use with `.add` blend.
    static func glow(_ hex: UInt32, size: Int = 32) -> SKTexture {
        let key = "glow-\(hex)-\(size)"
        if let t = cache[key] { return t }
        let c = NSColor(hex: hex)
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4,
                            space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let colors = [c.withAlphaComponent(1).cgColor, c.withAlphaComponent(0.35).cgColor, c.withAlphaComponent(0).cgColor] as CFArray
        let g = CGGradient(colorsSpace: cs, colors: colors, locations: [0, 0.35, 1])!
        let mid = CGPoint(x: CGFloat(size) / 2, y: CGFloat(size) / 2)
        ctx.drawRadialGradient(g, startCenter: mid, startRadius: 0, endCenter: mid, endRadius: CGFloat(size) / 2, options: [])
        let t = SKTexture(cgImage: ctx.makeImage()!)
        t.filteringMode = .linear
        cache[key] = t
        return t
    }

    /// Vertical gradient (top → bottom), smooth.
    static func vGradient(top: UInt32, bottom: UInt32) -> SKTexture {
        let key = "vg-\(top)-\(bottom)"
        if let t = cache[key] { return t }
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        let ctx = CGContext(data: nil, width: 4, height: 64, bitsPerComponent: 8, bytesPerRow: 16,
                            space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let g = CGGradient(colorsSpace: cs, colors: [NSColor(hex: bottom).cgColor, NSColor(hex: top).cgColor] as CFArray,
                           locations: [0, 1])!
        ctx.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: 64), options: [])
        let t = SKTexture(cgImage: ctx.makeImage()!)
        t.filteringMode = .linear
        cache[key] = t
        return t
    }

    private static func make(_ rows: [String], _ palette: [Character: UInt32]) -> SKTexture {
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
        return t
    }
}
