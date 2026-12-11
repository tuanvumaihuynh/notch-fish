import SpriteKit
import SwiftUI

/// Hosts the shared SKView inside a fresh container each time (safe across section switches).
struct AquariumTank: NSViewRepresentable {
    let stage: AquariumStage

    func makeNSView(context: Context) -> NSView {
        let container = NSView()
        attach(to: container)
        return container
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        if stage.view.superview !== nsView { attach(to: nsView) }
    }

    private func attach(to container: NSView) {
        stage.view.removeFromSuperview()
        stage.view.frame = container.bounds
        stage.view.autoresizingMask = [.width, .height]
        container.addSubview(stage.view)
        stage.setVisible(true)
    }
}

struct AquariumView: View {
    @ObservedObject var game: Game
    private let stage: AquariumStage

    init(game: Game) {
        self.game = game
        self.stage = AquariumStage.get(game)
    }

    var body: some View {
        ZStack(alignment: .top) {
            AquariumTank(stage: stage)
                .ignoresSafeArea()

            VStack(spacing: 0) {
                StatsBar(game: game)
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                Spacer(minLength: 0)
                if !game.recent.isEmpty {
                    RecentStrip(recent: Array(game.recent.prefix(6)))
                        .padding(.horizontal, 20)
                        .padding(.bottom, 16)
                }
            }

            if game.dexCaughtCount == 0 {
                EmptyTank()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .allowsHitTesting(false)
            }

            HoverTag(hover: stage.hover, game: game)
                .allowsHitTesting(false)
        }
    }
}

// MARK: - Overlay pieces

private struct StatsBar: View {
    @ObservedObject var game: Game

    var body: some View {
        HStack(spacing: 0) {
            Stat(value: "\(game.today.catches)", label: "caught today", symbol: "sun.max.fill", tint: Color(hex: 0xFFD166))
            divider
            Stat(value: Fmt.gold(game.today.gold), label: "gold today", coin: true)
            divider
            Stat(value: game.totalCatches.formatted(), label: "fish all-time", symbol: "fish.fill", tint: Theme.accent)
            divider
            let pct = Int((Double(game.dexCaughtCount) / Double(max(1, Catalog.dexSpecies.count)) * 100).rounded())
            Stat(value: "\(pct)%", label: "\(game.dexCaughtCount) of \(Catalog.dexSpecies.count) species",
                 symbol: "book.closed.fill", tint: Color(hex: 0xB79CFF))
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 8)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.1), lineWidth: 0.6))
        .shadow(color: .black.opacity(0.25), radius: 18, y: 8)
    }

    private var divider: some View {
        Rectangle().fill(Color.white.opacity(0.1)).frame(width: 0.6, height: 30)
    }
}

private struct Stat: View {
    let value: String
    let label: String
    var symbol: String? = nil
    var tint: Color = .white
    var coin = false

    var body: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle().fill(Color.white.opacity(0.07)).frame(width: 30, height: 30)
                if coin { Coin(size: 13) } else if let symbol {
                    Image(systemName: symbol).font(.system(size: 13, weight: .semibold)).foregroundStyle(tint)
                }
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(value)
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(.white)
                Text(label).font(Theme.label(10.5, .medium)).foregroundStyle(Theme.secondary).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity)
        .animation(.snappy, value: value)
    }
}

private struct RecentStrip: View {
    let recent: [CatchResult]

    var body: some View {
        GeometryReader { geo in
            let fit = max(1, Int((geo.size.width - 70) / 148))
            HStack(spacing: 8) {
                Text("RECENT")
                    .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                    .tracking(1.2)
                    .foregroundStyle(Theme.tertiary)
                    .fixedSize()
                    .padding(.trailing, 2)
                ForEach(recent.prefix(fit)) { r in
                    RecentPill(r: r)
                        .transition(.move(edge: .leading).combined(with: .opacity))
                }
                Spacer(minLength: 0)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 40)
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: recent.map(\.id))
    }
}

private struct RecentPill: View {
    let r: CatchResult
    var body: some View {
        HStack(spacing: 7) {
            PixelFish(species: r.species, box: CGSize(width: 28, height: 18), maxScale: 3)
                .frame(width: 28, height: 18)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 3) {
                    Text(r.species.name).font(Theme.label(11, .semibold)).foregroundStyle(.white).lineLimit(1)
                    if r.lucky { Image(systemName: "sparkles").font(.system(size: 8, weight: .bold)).foregroundStyle(Theme.gold) }
                }
                HStack(spacing: 3) {
                    Text("+\(Fmt.gold(r.gold))").foregroundStyle(Theme.gold)
                    if r.isNew { Text("NEW").font(.system(size: 7.5, weight: .heavy, design: .rounded)).foregroundStyle(Theme.accent) }
                }
                .font(Theme.label(10, .semibold))
            }
            .frame(maxWidth: 92, alignment: .leading)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(Capsule().fill(Color.black.opacity(0.32)))
        .overlay(Capsule().strokeBorder(r.species.rarity.color.opacity(0.35), lineWidth: 0.7))
        .help("\(r.species.name) · \(Fmt.kg(r.weightKg)) · \(Fmt.ago(r.date))")
    }
}

private struct EmptyTank: View {
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "fish")
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(Theme.accent.opacity(0.8))
            Text("Your aquarium fills up as you fish.")
                .font(Theme.label(16, .semibold))
                .foregroundStyle(.white)
            Text("Keep working — the fisher's on it.")
                .font(Theme.label(13, .regular))
                .foregroundStyle(Theme.secondary)
        }
        .padding(28)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

private struct HoverTag: View {
    @ObservedObject var hover: AquariumHover
    @ObservedObject var game: Game

    var body: some View {
        GeometryReader { _ in
            if let info = hover.info, let s = Catalog.byID[info.speciesID] {
                let entry = game.dex[s.id]
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(s.name).font(Theme.label(12.5, .bold)).foregroundStyle(.white)
                        RarityChip(rarity: s.rarity, compact: true)
                    }
                    HStack(spacing: 6) {
                        Label("\(entry?.count ?? 0)", systemImage: "number")
                        Label(Fmt.kg(entry?.bestKg ?? 0), systemImage: "scalemass")
                    }
                    .labelStyle(TightLabel())
                    .font(Theme.label(10.5, .medium))
                    .foregroundStyle(Theme.secondary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(s.rarity.color.opacity(0.45), lineWidth: 0.7))
                .shadow(color: .black.opacity(0.3), radius: 10, y: 4)
                .fixedSize()
                .position(x: info.point.x, y: info.point.y - 26)
                .transition(.opacity.combined(with: .scale(scale: 0.92)))
                .id(info.speciesID)
            }
        }
        .animation(.easeOut(duration: 0.12), value: hover.info?.speciesID)
    }
}

struct TightLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) { configuration.icon.imageScale(.small); configuration.title }
    }
}
