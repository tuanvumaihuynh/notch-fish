// Generates AppIcon.iconset PNGs procedurally: a pixel fish hanging from the notch on a dark rounded square.
// Usage: swift scripts/make_icon.swift <out.iconset>
import AppKit
import ImageIO
import UniformTypeIdentifiers

let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.iconset")
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

func rgb(_ hex: UInt32) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
}

let fish = [
    "...ooooo....",
    ".ooooooooo.t",
    "owkooooooott",
    "oooooooooott",
    ".ooddddddo.t",
    "...ddddd....",
]
let palette: [Character: UInt32] = ["o": 0xF28C38, "d": 0xC25A1C, "t": 0xF6B26B, "w": 0xFFFFFF, "k": 0x111111]

func render(_ size: Int) -> CGImage {
    let s = CGFloat(size)
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.interpolationQuality = .none
    // Body (Apple grid: ~10% inset, ~22.5% corner radius)
    let inset = s * 0.1
    let body = CGRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let path = CGPath(roundedRect: body, cornerWidth: body.width * 0.225, cornerHeight: body.width * 0.225, transform: nil)
    ctx.addPath(path)
    ctx.clip()
    let grad = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                          colors: [rgb(0x0B2545), rgb(0x05070D)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: body.minY), end: CGPoint(x: 0, y: body.maxY), options: [])
    // Water line
    ctx.setFillColor(rgb(0x13315C))
    ctx.fill(CGRect(x: body.minX, y: body.minY, width: body.width, height: body.height * 0.3))
    // Notch at the top
    let notchW = body.width * 0.34, notchH = body.height * 0.11
    let notch = CGRect(x: s / 2 - notchW / 2, y: body.maxY - notchH, width: notchW, height: notchH + 4)
    ctx.setFillColor(rgb(0x000000))
    ctx.addPath(CGPath(roundedRect: notch, cornerWidth: notchH * 0.5, cornerHeight: notchH * 0.5, transform: nil))
    ctx.fillPath()
    // Pixel fish
    let px = (body.width * 0.62 / CGFloat(fish[0].count)).rounded(.down)
    let fw = px * CGFloat(fish[0].count), fh = px * CGFloat(fish.count)
    let fx = s / 2 - px * 0.5 - fw * 0.25, fy = body.minY + body.height * 0.3
    // Fishing line from the notch to the fish's mouth
    ctx.setFillColor(rgb(0xD9E2EC))
    let lineW = max(1, px * 0.35)
    ctx.fill(CGRect(x: s / 2 - lineW / 2, y: fy + fh - px * 2, width: lineW, height: notch.minY - (fy + fh - px * 2)))
    for (row, line) in fish.enumerated() {
        for (col, ch) in line.enumerated() {
            guard let c = palette[ch] else { continue }
            ctx.setFillColor(rgb(c))
            ctx.fill(CGRect(x: fx + CGFloat(col) * px, y: fy + fh - CGFloat(row + 1) * px, width: px, height: px))
        }
    }
    return ctx.makeImage()!
}

func write(_ img: CGImage, _ name: String) {
    let url = out.appendingPathComponent(name)
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, img, nil)
    CGImageDestinationFinalize(dest)
}

for base in [16, 32, 128, 256, 512] {
    write(render(base), "icon_\(base)x\(base).png")
    write(render(base * 2), "icon_\(base)x\(base)@2x.png")
}
print("Wrote \(out.path)")
