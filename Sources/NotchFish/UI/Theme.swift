import SwiftUI
import AppKit

/// Hook for UI sounds; the lead wires this to the Scene's Sound engine.
/// Names used: "tap", "coin", "buy", "augment", "reroll", "gachaPull", "gachaReveal.<rarityRaw>", "equip", "tab".
enum UISound {
    static var play: ((String) -> Void)?
}

enum Theme {
    static func font(_ size: CGFloat, _ weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
    static func mono(_ size: CGFloat, _ weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
    static let bg = Color.black
    static let card = Color.white.opacity(0.055)
    static let cardHi = Color.white.opacity(0.10)
    static let stroke = Color.white.opacity(0.09)
    static let dim = Color.white.opacity(0.45)
    static let faint = Color.white.opacity(0.25)
    static let gold = Color(hex: 0xFFCB3C)
    static let pearl = Color(hex: 0xDCE6FF)
    static let purple = Color(hex: 0xB46BFF)
    static let cursor = Color(hex: 0x7FDBFF)
}

extension Color {
    init(hex: UInt32) { self.init(nsColor: NSColor(hex: hex)) }
}

func fmt(_ n: Int) -> String {
    let d = Double(n)
    if d >= 1_000_000 { return String(format: "%.1fM", d / 1_000_000) }
    if d >= 10_000 { return String(format: "%.1fk", d / 1_000) }
    return "\(n)"
}

func fmtKg(_ kg: Double) -> String {
    if kg >= 1000 { return String(format: "%.1ft", kg / 1000) }
    if kg >= 10 { return String(format: "%.0fkg", kg) }
    if kg >= 1 { return String(format: "%.1fkg", kg) }
    return String(format: "%.0fg", kg * 1000)
}

/// Rounded card with optional accent border and keyboard-cursor ring.
struct CardStyle: ViewModifier {
    var accent: Color? = nil
    var selected = false
    var enabled = true
    var radius: CGFloat = 8
    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(enabled ? Theme.card : Color.white.opacity(0.025)))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(selected ? Theme.cursor : (accent ?? Theme.stroke),
                              lineWidth: selected ? 1.5 : 1))
            .shadow(color: selected ? Theme.cursor.opacity(0.35) : .clear, radius: 6)
    }
}

extension View {
    func card(accent: Color? = nil, selected: Bool = false, enabled: Bool = true, radius: CGFloat = 8) -> some View {
        modifier(CardStyle(accent: accent, selected: selected, enabled: enabled, radius: radius))
    }
}

/// Plain button style with a subtle press scale.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .brightness(configuration.isPressed ? 0.08 : 0)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
            .contentShape(Rectangle())
    }
}

/// Tiny pixel-ish fish glyph drawn with shapes, tinted per species.
struct FishGlyph: View {
    let shape: FishShape
    let color: Color
    let accent: Color
    var silhouette = false

    var body: some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height
            let body = silhouette ? Color.white.opacity(0.12) : color
            let acc = silhouette ? Color.white.opacity(0.06) : accent
            func fill(_ p: Path, _ c: Color) { ctx.fill(p, with: .color(c)) }
            switch shape {
            case .clam:
                fill(Path(ellipseIn: CGRect(x: w * 0.15, y: h * 0.3, width: w * 0.7, height: h * 0.5)), body)
                fill(Path(CGRect(x: w * 0.15, y: h * 0.52, width: w * 0.7, height: h * 0.05)), acc)
            case .chest:
                fill(Path(roundedRect: CGRect(x: w * 0.18, y: h * 0.3, width: w * 0.64, height: h * 0.45), cornerRadius: 2), body)
                fill(Path(CGRect(x: w * 0.18, y: h * 0.42, width: w * 0.64, height: h * 0.06)), acc)
                fill(Path(CGRect(x: w * 0.46, y: h * 0.42, width: w * 0.08, height: h * 0.14)), acc)
            case .boot:
                var p = Path()
                p.addRect(CGRect(x: w * 0.35, y: h * 0.2, width: w * 0.25, height: h * 0.45))
                p.addRoundedRect(in: CGRect(x: w * 0.2, y: h * 0.55, width: w * 0.55, height: h * 0.22), cornerSize: CGSize(width: 3, height: 3))
                fill(p, body)
                fill(Path(CGRect(x: w * 0.2, y: h * 0.72, width: w * 0.55, height: h * 0.05)), acc)
            case .crab:
                fill(Path(ellipseIn: CGRect(x: w * 0.25, y: h * 0.38, width: w * 0.5, height: h * 0.32)), body)
                fill(Path(ellipseIn: CGRect(x: w * 0.08, y: h * 0.25, width: w * 0.2, height: h * 0.2)), body)
                fill(Path(ellipseIn: CGRect(x: w * 0.72, y: h * 0.25, width: w * 0.2, height: h * 0.2)), body)
                for i in 0..<3 {
                    fill(Path(CGRect(x: w * (0.3 + Double(i) * 0.15), y: h * 0.68, width: w * 0.04, height: h * 0.12)), acc)
                }
            case .jelly:
                fill(Path(ellipseIn: CGRect(x: w * 0.25, y: h * 0.15, width: w * 0.5, height: h * 0.4)), body)
                for i in 0..<4 {
                    fill(Path(CGRect(x: w * (0.3 + Double(i) * 0.12), y: h * 0.45, width: w * 0.04, height: h * 0.35)), acc)
                }
            default:
                let (bw, bh): (CGFloat, CGFloat) = {
                    switch shape {
                    case .small: return (0.42, 0.3)
                    case .round: return (0.5, 0.48)
                    case .long: return (0.62, 0.28)
                    case .flat: return (0.48, 0.5)
                    case .eel: return (0.72, 0.18)
                    case .shark: return (0.64, 0.32)
                    default: return (0.5, 0.35)
                    }
                }()
                let bx = (1 - bw) / 2 - 0.06
                let rect = CGRect(x: w * bx, y: h * (0.5 - bh / 2), width: w * bw, height: h * bh)
                // tail
                var tail = Path()
                tail.move(to: CGPoint(x: rect.maxX - 2, y: h * 0.5))
                tail.addLine(to: CGPoint(x: rect.maxX + w * 0.16, y: h * (0.5 - bh / 2)))
                tail.addLine(to: CGPoint(x: rect.maxX + w * 0.16, y: h * (0.5 + bh / 2)))
                tail.closeSubpath()
                fill(tail, acc)
                if shape == .shark {
                    var fin = Path()
                    fin.move(to: CGPoint(x: rect.midX - w * 0.05, y: rect.minY + 1))
                    fin.addLine(to: CGPoint(x: rect.midX + w * 0.02, y: rect.minY - h * 0.18))
                    fin.addLine(to: CGPoint(x: rect.midX + w * 0.08, y: rect.minY + 1))
                    fill(fin, body)
                }
                fill(Path(ellipseIn: rect), body)
                if shape == .flat || shape == .round {
                    fill(Path(CGRect(x: rect.midX, y: rect.minY + rect.height * 0.15, width: w * 0.05, height: rect.height * 0.7)), acc.opacity(0.7))
                }
                if !silhouette {
                    let e = max(2, h * 0.09)
                    fill(Path(ellipseIn: CGRect(x: rect.minX + rect.width * 0.18, y: rect.minY + rect.height * 0.28, width: e, height: e)), .black)
                }
            }
        }
    }
}

/// Pulsing dot/badge used for pending augment offers.
struct PulseBadge: View {
    var color: Color = Theme.purple
    @State private var on = false
    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 6, height: 6)
            .shadow(color: color, radius: on ? 5 : 1)
            .scaleEffect(on ? 1.25 : 0.85)
            .onAppear { withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) { on = true } }
    }
}
