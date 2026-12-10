import SwiftUI

/// Holds the latest pull results so both clicks and keyboard pulls trigger the reveal.
final class GachaRevealStore: ObservableObject {
    static let shared = GachaRevealStore()
    @Published var pulls: [GachaPull] = []
    @Published var token = UUID()
}

struct GachaTab: View {
    @ObservedObject var game: Game
    @ObservedObject var model: DrawerModel
    @ObservedObject private var reveal = GachaRevealStore.shared

    static func doPull(_ n: Int, game: Game) {
        let results = game.pull(n)
        guard !results.isEmpty else { return }
        UISound.play?("gachaPull")
        GachaRevealStore.shared.pulls = results
        GachaRevealStore.shared.token = UUID()
    }

    var body: some View {
        ZStack {
            HStack(alignment: .top, spacing: 10) {
                PullPanel(game: game, model: model)
                    .frame(width: 150)
                VStack(alignment: .leading, spacing: 6) {
                    EquippedSlots(game: game)
                    Collection(game: game, model: model)
                }
            }
            if !reveal.pulls.isEmpty {
                RevealOverlay(pulls: reveal.pulls, token: reveal.token) {
                    withAnimation(.easeOut(duration: 0.2)) { reveal.pulls = [] }
                }
                .transition(.opacity)
            }
        }
    }
}

// MARK: - Pull panel

private struct PullPanel: View {
    @ObservedObject var game: Game
    @ObservedObject var model: DrawerModel

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                Text("🦪").font(.system(size: 13))
                Text(fmt(game.pearls)).font(Theme.mono(15, .bold)).foregroundStyle(Theme.pearl)
                    .contentTransition(.numericText(value: Double(game.pearls)))
                    .animation(.snappy, value: game.pearls)
                Text("pearls").font(Theme.font(9.5)).foregroundStyle(Theme.faint)
            }
            pullButton(count: 1, cost: Gacha.pullCost, index: 0)
            pullButton(count: 10, cost: Gacha.tenPullCost, index: 1)
            VStack(alignment: .leading, spacing: 1) {
                pity("Epic", left: Gacha.epicPity - game.pityEpic, color: Rarity.epic.color)
                pity("Legendary", left: Gacha.legendPity - game.pityLegend, color: Rarity.legendary.color)
            }
            .padding(.top, 1)
        }
    }

    private func pullButton(count: Int, cost: Int, index: Int) -> some View {
        let can = game.pearls >= cost
        let selected = model.keyboardActive && model.cursor == index
        return Button { GachaTab.doPull(count, game: game) } label: {
            HStack(spacing: 4) {
                Text(count == 1 ? "Pull ×1" : "Pull ×10").font(Theme.font(11, .bold))
                Spacer(minLength: 0)
                Text("🦪\(cost)").font(Theme.mono(10, .bold)).foregroundStyle(can ? Theme.pearl : Theme.faint)
            }
            .padding(.horizontal, 9).padding(.vertical, 5)
            .foregroundStyle(can ? .white : Theme.faint)
            .background(
                RoundedRectangle(cornerRadius: 7)
                    .fill(can ? LinearGradient(colors: [Theme.purple.opacity(count == 10 ? 0.55 : 0.35), Color(hex: 0x4DA3FF).opacity(0.25)],
                                               startPoint: .leading, endPoint: .trailing)
                              : LinearGradient(colors: [Color.white.opacity(0.04)], startPoint: .leading, endPoint: .trailing))
            )
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(selected ? Theme.cursor : (can ? Theme.purple.opacity(0.6) : Theme.stroke),
                                                                    lineWidth: selected ? 1.5 : 1))
        }
        .buttonStyle(PressStyle())
        .disabled(!can)
    }

    private func pity(_ label: String, left: Int, color: Color) -> some View {
        HStack(spacing: 3) {
            Circle().fill(color).frame(width: 5, height: 5)
            Text("\(label) pity in").foregroundStyle(Theme.faint)
            Text("\(max(1, left))").foregroundStyle(color).bold()
        }
        .font(Theme.mono(9))
    }
}

// MARK: - Equipped

private struct EquippedSlots: View {
    @ObservedObject var game: Game
    var body: some View {
        HStack(spacing: 6) {
            slot("LURE", game.equippedLure)
            slot("PET", game.equippedPet)
        }
    }

    private func slot(_ title: String, _ id: String?) -> some View {
        let item = id.flatMap { Gacha.byID[$0] }
        return HStack(spacing: 6) {
            Text(item?.emoji ?? "·").font(.system(size: 15)).frame(width: 22)
                .opacity(item == nil ? 0.3 : 1)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 4) {
                    Text(title).font(Theme.mono(8, .bold)).foregroundStyle(Theme.faint)
                    if let item { Stars(n: game.stars(item.id), color: item.rarity.color, size: 7) }
                }
                Text(item.map { "\($0.name) · \($0.effect(game.stars($0.id)))" } ?? "Empty — pull to find one")
                    .font(Theme.font(9.5, item == nil ? .regular : .semibold))
                    .foregroundStyle(item == nil ? Theme.faint : .white.opacity(0.85))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 6).padding(.vertical, 4)
        .frame(maxWidth: .infinity)
        .card(accent: item.map { $0.rarity.color.opacity(0.45) }, radius: 7)
    }
}

// MARK: - Collection

private struct Collection: View {
    @ObservedObject var game: Game
    @ObservedObject var model: DrawerModel

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Array(Gacha.items.enumerated()), id: \.element.id) { i, item in
                ItemTile(game: game, item: item, selected: model.keyboardActive && model.cursor == i + 2)
            }
        }
    }
}

private struct ItemTile: View {
    @ObservedObject var game: Game
    let item: GachaItem
    let selected: Bool
    @State private var hover = false

    var body: some View {
        let stars = game.stars(item.id)
        let owned = stars > 0
        let equipped = game.equippedLure == item.id || game.equippedPet == item.id
        let rc = item.rarity.color
        Button {
            guard owned else { return }
            game.equip(item.id)
            UISound.play?("equip")
        } label: {
            VStack(spacing: 2) {
                Text(owned ? item.emoji : "?")
                    .font(.system(size: owned ? 17 : 13, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.faint)
                    .saturation(owned ? 1 : 0)
                    .frame(height: 22)
                Text(owned ? item.name : "???")
                    .font(Theme.font(8, .semibold))
                    .foregroundStyle(owned ? .white.opacity(0.8) : Theme.faint)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if owned { Stars(n: stars, color: rc, size: 6) } else {
                    Text(item.kind == .lure ? "lure" : "pet").font(Theme.mono(7)).foregroundStyle(Theme.faint)
                }
            }
            .padding(.vertical, 5).padding(.horizontal, 2)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(RoundedRectangle(cornerRadius: 7).fill(owned ? rc.opacity(equipped ? 0.22 : 0.09) : Color.white.opacity(0.03)))
            .overlay(RoundedRectangle(cornerRadius: 7)
                .strokeBorder(selected ? Theme.cursor : (equipped ? rc : (owned ? rc.opacity(0.35) : Theme.stroke)),
                              lineWidth: selected || equipped ? 1.5 : 1))
            .overlay(alignment: .topTrailing) {
                if equipped {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 8)).foregroundStyle(rc).padding(2)
                }
            }
            .scaleEffect(hover && owned ? 1.04 : 1)
        }
        .buttonStyle(PressStyle())
        .onHover { hover = $0 }
        .help(owned ? "\(item.name) (\(item.rarity.name)) — \(item.effect(stars))\(equipped ? " · equipped" : " · click to equip")"
                    : "\(item.rarity.name) \(item.kind.rawValue) — not found yet")
        .animation(.easeOut(duration: 0.15), value: hover)
    }
}

struct Stars: View {
    let n: Int
    let color: Color
    var size: CGFloat = 7
    var body: some View {
        HStack(spacing: 0.5) {
            ForEach(0..<Gacha.maxStars, id: \.self) { i in
                Image(systemName: "star.fill")
                    .font(.system(size: size))
                    .foregroundStyle(i < n ? color : Color.white.opacity(0.12))
            }
        }
    }
}

// MARK: - Reveal

private struct RevealOverlay: View {
    let pulls: [GachaPull]
    let token: UUID
    let dismiss: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.92)
            VStack(spacing: 6) {
                HStack(spacing: pulls.count > 1 ? 4 : 0) {
                    ForEach(Array(pulls.enumerated()), id: \.element.id) { i, p in
                        RevealCard(pull: p, index: i, single: pulls.count == 1)
                            .frame(maxWidth: pulls.count == 1 ? 120 : .infinity)
                    }
                }
                .id(token)
                Text("click to continue")
                    .font(Theme.mono(8.5))
                    .foregroundStyle(Theme.faint)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())
        .onTapGesture(perform: dismiss)
    }
}

private struct RevealCard: View {
    let pull: GachaPull
    let index: Int
    let single: Bool
    @State private var flipped = false
    @State private var spin = 0.0
    @State private var glow = false

    var body: some View {
        let rc = pull.item.rarity.color
        let legendary = pull.item.rarity == .legendary
        ZStack {
            // Back
            RoundedRectangle(cornerRadius: 8)
                .fill(LinearGradient(colors: [Color(hex: 0x1B2A4A), Color(hex: 0x0E1426)], startPoint: .top, endPoint: .bottom))
                .overlay(Text("🦪").font(.system(size: 16)).opacity(0.5))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.white.opacity(0.15), lineWidth: 1))
                .opacity(flipped ? 0 : 1)
            // Front
            VStack(spacing: 3) {
                Text(pull.item.emoji).font(.system(size: single ? 30 : 20))
                    .scaleEffect(glow ? 1.08 : 1)
                Text(pull.item.name)
                    .font(Theme.font(single ? 11 : 8.5, .bold))
                    .lineLimit(1).minimumScaleFactor(0.6)
                Stars(n: pull.stars, color: rc, size: single ? 8 : 5.5)
                Text(pull.isNew ? "NEW" : "★ UP")
                    .font(Theme.mono(single ? 9 : 7, .heavy))
                    .foregroundStyle(pull.isNew ? .black : rc)
                    .padding(.horizontal, 4).padding(.vertical, 1)
                    .background(Capsule().fill(pull.isNew ? rc : Color.clear))
            }
            .padding(4)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 8).fill(RadialGradient(colors: [rc.opacity(0.35), Color.black],
                                                                              center: .center, startRadius: 2, endRadius: 60)))
            .overlay {
                if legendary {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(AngularGradient(colors: [.red, .orange, .yellow, .green, .cyan, .purple, .red],
                                                      center: .center, angle: .degrees(spin)), lineWidth: 2)
                } else {
                    RoundedRectangle(cornerRadius: 8).strokeBorder(rc, lineWidth: 1.5)
                }
            }
            .shadow(color: rc.opacity(glow ? 0.9 : 0.3), radius: legendary ? 12 : 6)
            .rotation3DEffect(.degrees(flipped ? 0 : 180), axis: (x: 0, y: 1, z: 0))
            .opacity(flipped ? 1 : 0)
        }
        .frame(height: single ? 112 : 92)
        .rotation3DEffect(.degrees(flipped ? 0 : -8), axis: (x: 0, y: 1, z: 0))
        .onAppear {
            let delay = 0.25 + Double(index) * 0.14 + (legendary ? 0.35 : 0)
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                withAnimation(.spring(response: 0.45, dampingFraction: 0.7)) { flipped = true }
                UISound.play?("gachaReveal.\(pull.item.rarity.rawValue)")
                if pull.item.rarity >= .epic {
                    withAnimation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true)) { glow = true }
                }
                if legendary {
                    withAnimation(.linear(duration: 2).repeatForever(autoreverses: false)) { spin = 360 }
                }
            }
        }
    }
}
