import AppKit
import SwiftUI

/// Visual language for the main window: a calm, dark aquatic theme.
enum Theme {
    static let accent = Color(hex: 0x4FD1E8)        // sea-glass cyan
    static let gold = Color(hex: 0xFFC94D)
    static let goldDeep = Color(hex: 0xE89B1F)
    static let ink = Color(hex: 0x07131D)
    static let card = Color.white.opacity(0.045)
    static let cardHover = Color.white.opacity(0.075)
    static let stroke = Color.white.opacity(0.08)
    static let secondary = Color.white.opacity(0.58)
    static let tertiary = Color.white.opacity(0.36)

    /// Deep-water background used behind non-aquarium sections.
    static var backdrop: some View {
        LinearGradient(colors: [Color(hex: 0x0D2233), Color(hex: 0x081620), Color(hex: 0x060F17)],
                       startPoint: .top, endPoint: .bottom)
    }

    static func title(_ size: CGFloat = 26) -> Font { .system(size: size, weight: .bold, design: .rounded) }
    static func label(_ size: CGFloat = 13, _ weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }
}

enum Fmt {
    static func gold(_ v: Int) -> String {
        if v >= 1_000_000 { return String(format: "%.1fM", Double(v) / 1_000_000) }
        if v >= 100_000 { return String(format: "%.0fk", Double(v) / 1_000) }
        return v.formatted(.number.grouping(.automatic))
    }
    static func kg(_ v: Double) -> String {
        if v >= 1000 { return String(format: "%.1f t", v / 1000) }
        if v >= 10 { return String(format: "%.0f kg", v) }
        if v >= 1 { return String(format: "%.1f kg", v) }
        return String(format: "%.0f g", v * 1000)
    }
    static func ago(_ d: Date) -> String {
        let s = Date().timeIntervalSince(d)
        if s < 60 { return "just now" }
        if s < 3600 { return "\(Int(s / 60))m ago" }
        if s < 86400 { return "\(Int(s / 3600))h ago" }
        return "\(Int(s / 86400))d ago"
    }
}

/// Caches NSImages of pixel fish (cgImage extraction isn't free).
enum PixelCache {
    private static var images: [String: NSImage] = [:]
    static func image(_ s: Species, caught: Bool) -> NSImage {
        let key = "\(s.id)-\(caught)"
        if let i = images[key] { return i }
        let i = caught ? FishArt.image(for: s) : FishArt.silhouetteImage(for: s)
        images[key] = i
        return i
    }
}

/// Crisp pixel-art fish scaled by an integer factor to fit `box`.
struct PixelFish: View {
    let species: Species
    var caught = true
    var box = CGSize(width: 64, height: 40)
    var maxScale: CGFloat = 8

    var body: some View {
        let img = PixelCache.image(species, caught: caught)
        let s = img.size
        let scale = max(1, min(maxScale, floor(min(box.width / max(1, s.width), box.height / max(1, s.height)))))
        Image(nsImage: img)
            .interpolation(.none)
            .resizable()
            .frame(width: s.width * scale, height: s.height * scale)
    }
}

/// Small shiny coin glyph.
struct Coin: View {
    var size: CGFloat = 12
    var body: some View {
        Circle()
            .fill(LinearGradient(colors: [Theme.gold, Theme.goldDeep], startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(Circle().inset(by: size * 0.22).stroke(Color.white.opacity(0.45), lineWidth: max(0.8, size * 0.08)))
            .frame(width: size, height: size)
            .shadow(color: Theme.gold.opacity(0.35), radius: size * 0.25)
    }
}

struct RarityChip: View {
    let rarity: Rarity
    var compact = false
    var body: some View {
        Text(rarity.name.uppercased())
            .font(.system(size: compact ? 8.5 : 9.5, weight: .heavy, design: .rounded))
            .tracking(0.6)
            .foregroundStyle(rarity.color)
            .padding(.horizontal, compact ? 5 : 7)
            .padding(.vertical, compact ? 2 : 3)
            .background(Capsule().fill(rarity.color.opacity(0.14)))
            .overlay(Capsule().stroke(rarity.color.opacity(0.28), lineWidth: 0.5))
    }
}

/// Rounded "glass" card surface with a subtle hover lift.
struct CardSurface: ViewModifier {
    var radius: CGFloat = 16
    var hoverable = true
    @State private var hovering = false
    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(hovering && hoverable ? Theme.cardHover : Theme.card))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(Theme.stroke, lineWidth: 0.6))
            .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hovering = h } }
    }
}

extension View {
    func card(radius: CGFloat = 16, hoverable: Bool = true) -> some View {
        modifier(CardSurface(radius: radius, hoverable: hoverable))
    }
}

/// Section page header used by Shop / Fish-dex / Settings.
struct PageHeader<Trailing: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var trailing: Trailing
    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(Theme.title(28)).foregroundStyle(.white)
                Text(subtitle).font(Theme.label(13, .regular)).foregroundStyle(Theme.secondary)
            }
            Spacer()
            trailing
        }
    }
}

struct GoldPill: View {
    let amount: Int
    var big = false
    var body: some View {
        HStack(spacing: big ? 8 : 6) {
            Coin(size: big ? 16 : 12)
            Text(Fmt.gold(amount))
                .font(.system(size: big ? 17 : 13, weight: .bold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())
                .foregroundStyle(.white)
        }
        .padding(.horizontal, big ? 14 : 10)
        .padding(.vertical, big ? 8 : 5)
        .background(Capsule().fill(Color.white.opacity(0.06)))
        .overlay(Capsule().strokeBorder(Theme.gold.opacity(0.22), lineWidth: 0.6))
        .animation(.snappy, value: amount)
    }
}


// MARK: - Animation gating

private struct AnimationsLiveKey: EnvironmentKey { static let defaultValue = true }

extension EnvironmentValues {
    /// False when the hosting window/card isn't visible: decorative TimelineView animations pause.
    var animationsLive: Bool {
        get { self[AnimationsLiveKey.self] }
        set { self[AnimationsLiveKey.self] = newValue }
    }
}
