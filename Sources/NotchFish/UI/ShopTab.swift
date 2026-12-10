import SwiftUI

struct ShopTab: View {
    @ObservedObject var game: Game
    @ObservedObject var model: DrawerModel

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                ForEach(Array(UpgradeKind.allCases.enumerated()), id: \.element) { i, k in
                    UpgradeCard(game: game, kind: k, selected: model.keyboardActive && model.cursor == i)
                }
            }
            StatReadout(game: game)
        }
    }
}

private struct UpgradeCard: View {
    @ObservedObject var game: Game
    let kind: UpgradeKind
    let selected: Bool
    @State private var flash = false

    var body: some View {
        let lvl = game.level(kind)
        let maxed = lvl >= kind.maxLevel
        let can = game.canBuy(kind)
        Button {
            guard can else { return }
            game.buy(kind)
            UISound.play?("buy")
            flash = true
            withAnimation(.easeOut(duration: 0.45)) { flash = false }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Text(kind.emoji).font(.system(size: 14))
                    VStack(alignment: .leading, spacing: 0) {
                        Text(kind.name).font(Theme.font(11.5, .semibold))
                        Text(maxed ? "MAX" : "Lv \(lvl)/\(kind.maxLevel)")
                            .font(Theme.mono(9, .medium))
                            .foregroundStyle(maxed ? Theme.gold : Theme.dim)
                    }
                    Spacer(minLength: 0)
                }
                LevelPips(level: lvl, max: kind.maxLevel)
                Text(kind.effect)
                    .font(Theme.font(9.5))
                    .foregroundStyle(Theme.dim)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 24, alignment: .topLeading)
                HStack(spacing: 3) {
                    if maxed {
                        Text("Maxed").font(Theme.mono(10, .bold)).foregroundStyle(Theme.gold.opacity(0.7))
                    } else {
                        Circle().fill(Theme.gold).frame(width: 6, height: 6)
                        Text(fmt(game.upgradeCost(kind)))
                            .font(Theme.mono(10.5, .bold))
                            .foregroundStyle(can ? Theme.gold : Theme.faint)
                    }
                    Spacer(minLength: 0)
                    if can {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.gold)
                    }
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(RoundedRectangle(cornerRadius: 5).fill(can ? Theme.gold.opacity(0.14) : Color.white.opacity(0.04)))
            }
            .padding(7)
            .frame(maxWidth: .infinity)
            .card(accent: can ? Theme.gold.opacity(0.35) : nil, selected: selected, enabled: can || maxed)
            .overlay(RoundedRectangle(cornerRadius: 8).fill(Theme.gold.opacity(flash ? 0.25 : 0)).allowsHitTesting(false))
            .opacity(can || maxed ? 1 : 0.72)
        }
        .buttonStyle(PressStyle())
        .disabled(!can)
    }
}

private struct LevelPips: View {
    let level: Int
    let max: Int
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.08))
                Capsule().fill(LinearGradient(colors: [Theme.gold.opacity(0.7), Theme.gold], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max == 0 ? 0 : w * CGFloat(level) / CGFloat(max))
            }
        }
        .frame(height: 3)
        .animation(.spring(response: 0.3), value: level)
    }
}

private struct StatReadout: View {
    @ObservedObject var game: Game
    var body: some View {
        HStack(spacing: 14) {
            stat("Bite", String(format: "~%.1fs", game.waitTime))
            stat("React", String(format: "%.1fs", game.reactionWindow))
            stat("Zone", "\(Int(game.zoneWidth * 100))%")
            stat("Luck", "+\(Int(game.luck * 100))%")
            stat("Gold", String(format: "×%.2f", game.goldMultiplier))
            stat("Bucket", "\(Int(game.offlineCapHours))h")
            Spacer(minLength: 0)
            Text("\(fmt(game.totalCatches)) caught")
                .font(Theme.mono(9.5))
                .foregroundStyle(Theme.faint)
        }
        .padding(.horizontal, 2)
    }

    private func stat(_ label: String, _ value: String) -> some View {
        HStack(spacing: 4) {
            Text(label.uppercased()).font(Theme.mono(8.5, .semibold)).foregroundStyle(Theme.faint)
            Text(value).font(Theme.mono(10, .semibold)).foregroundStyle(.white.opacity(0.85))
        }
    }
}
