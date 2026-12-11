import SwiftUI

struct ShopView: View {
    @ObservedObject var game: Game

    private let columns = [GridItem(.adaptive(minimum: 330, maximum: 520), spacing: 14)]

    var body: some View {
        ZStack {
            Theme.backdrop.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    PageHeader(title: "Tackle Shop", subtitle: "Upgrades keep working while you do.") {
                        GoldPill(amount: game.gold, big: true)
                    }
                    LazyVGrid(columns: columns, spacing: 14) {
                        ForEach(UpgradeKind.allCases) { k in
                            UpgradeCard(game: game, kind: k)
                        }
                    }
                    Text("Gold comes from every fish the fisher lands — even while you're away (up to your Bucket's limit).")
                        .font(Theme.label(11.5, .regular))
                        .foregroundStyle(Theme.tertiary)
                        .padding(.top, 2)
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 24)
            }
            .scrollIndicators(.never)
        }
    }
}

/// Stat line for an upgrade: label + formatted value for a given game state.
private struct StatSpec {
    let label: String
    let value: (Game) -> String
    /// Whether lower is better (just for arrow color semantics — always shown green when improved).
}

private extension UpgradeKind {
    var symbol: String {
        switch self {
        case .rod: return "figure.fishing"
        case .bait: return "timer"
        case .line: return "sparkle"
        case .luck: return "wand.and.stars"
        case .bucket: return "moon.zzz.fill"
        }
    }
    var tint: Color {
        switch self {
        case .rod: return Color(hex: 0x4FD1E8)
        case .bait: return Color(hex: 0x7BE495)
        case .line: return Color(hex: 0xFFC94D)
        case .luck: return Color(hex: 0xB79CFF)
        case .bucket: return Color(hex: 0x7AA7FF)
        }
    }
    var stat: StatSpec {
        switch self {
        case .rod: return StatSpec(label: "Slip-away chance") { String(format: "%.0f%%", $0.baseMissChance * 100) }
        case .bait: return StatSpec(label: "Average bite") { String(format: "%.0fs", $0.meanWait) }
        case .line: return StatSpec(label: "Gold per fish") { String(format: "×%.1f", $0.goldMultiplier) }
        case .luck: return StatSpec(label: "Rare fish boost") { String(format: "+%.0f%%", $0.luck * 100) }
        case .bucket: return StatSpec(label: "Away catching") { String(format: "%.0fh", $0.offlineCapHours) }
        }
    }
}

private struct UpgradeCard: View {
    @ObservedObject var game: Game
    let kind: UpgradeKind
    @State private var bump = 0
    @State private var flash = false

    var body: some View {
        let lvl = game.level(kind)
        let maxed = lvl >= kind.maxLevel
        let cost = game.upgradeCost(kind)
        let affordable = game.canBuy(kind)

        HStack(alignment: .top, spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(LinearGradient(colors: [kind.tint.opacity(0.32), kind.tint.opacity(0.1)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(kind.tint.opacity(0.35), lineWidth: 0.6))
                Image(systemName: kind.symbol)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(kind.tint)
                    .symbolEffect(.bounce, value: bump)
            }
            .frame(width: 46, height: 46)

            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text(kind.name).font(Theme.label(15, .bold)).foregroundStyle(.white)
                    Text("Lv \(lvl)").font(Theme.label(11, .semibold)).foregroundStyle(Theme.secondary)
                        .contentTransition(.numericText())
                    Spacer()
                }
                Text(kind.effect).font(Theme.label(12, .regular)).foregroundStyle(Theme.secondary)

                LevelDots(level: lvl, max: kind.maxLevel, tint: kind.tint)

                HStack(spacing: 6) {
                    Text(kind.stat.label).foregroundStyle(Theme.tertiary)
                    Text(kind.stat.value(game)).foregroundStyle(.white)
                    if !maxed {
                        Image(systemName: "arrow.right").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.tertiary)
                        Text(kind.stat.value(preview(lvl + 1))).foregroundStyle(Color(hex: 0x7BE495))
                    }
                }
                .font(Theme.label(11.5, .semibold))
                .monospacedDigit()

                HStack {
                    Spacer()
                    if maxed {
                        Label("Maxed", systemImage: "checkmark.seal.fill")
                            .font(Theme.label(12, .bold))
                            .foregroundStyle(kind.tint)
                            .padding(.horizontal, 12).padding(.vertical, 7)
                    } else {
                        BuyButton(cost: cost, enabled: affordable) {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                                game.buy(kind)
                                bump += 1
                                flash = true
                            }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { withAnimation { flash = false } }
                        }
                    }
                }
            }
        }
        .padding(16)
        .card()
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .strokeBorder(kind.tint.opacity(flash ? 0.7 : 0), lineWidth: 1.2))
        .scaleEffect(flash ? 1.015 : 1)
    }

    private func preview(_ level: Int) -> Game {
        let g = Game()
        g.upgrades = game.upgrades
        g.upgrades[kind] = level
        return g
    }
}

private struct LevelDots: View {
    let level: Int
    let max: Int
    let tint: Color
    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<max, id: \.self) { i in
                Capsule()
                    .fill(i < level ? tint : Color.white.opacity(0.1))
                    .frame(height: 5)
                    .shadow(color: i < level ? tint.opacity(0.5) : .clear, radius: 3)
            }
        }
        .frame(maxWidth: 260)
        .animation(.spring(response: 0.35, dampingFraction: 0.7), value: level)
    }
}

private struct BuyButton: View {
    let cost: Int
    let enabled: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text("Upgrade").font(Theme.label(12, .bold))
                Coin(size: 11)
                Text(Fmt.gold(cost)).font(Theme.label(12, .bold)).monospacedDigit()
            }
            .foregroundStyle(enabled ? Color(hex: 0x1A1205) : Theme.tertiary)
            .padding(.horizontal, 13)
            .padding(.vertical, 7)
            .background(
                Capsule().fill(enabled
                    ? AnyShapeStyle(LinearGradient(colors: [Theme.gold, Theme.goldDeep], startPoint: .top, endPoint: .bottom))
                    : AnyShapeStyle(Color.white.opacity(0.06)))
            )
            .overlay(Capsule().strokeBorder(Color.white.opacity(enabled ? 0.35 : 0.06), lineWidth: 0.6))
            .shadow(color: enabled ? Theme.gold.opacity(hovering ? 0.45 : 0.2) : .clear, radius: hovering ? 10 : 5)
            .scaleEffect(hovering && enabled ? 1.03 : 1)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .onHover { h in withAnimation(.easeOut(duration: 0.12)) { hovering = h } }
        .help(enabled ? "Buy" : "Not enough gold yet")
    }
}
