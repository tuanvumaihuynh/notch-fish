import SwiftUI

struct ExpeditionTab: View {
    @ObservedObject var game: Game
    @ObservedObject var model: DrawerModel
    @State private var dismissedRun: UUID?

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) { content }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 7) {
            RunProgress(game: game)
            if let offer = game.offer {
                OfferView(game: game, model: model, offer: offer)
                    .transition(.asymmetric(insertion: .scale(scale: 0.96).combined(with: .opacity), removal: .opacity))
                SynergyStrip(game: game, compact: true)
            } else {
                if let summary = game.lastRun, summary.id != dismissedRun {
                    RunSummaryCard(summary: summary) { withAnimation { dismissedRun = summary.id } }
                        .transition(.opacity)
                }
                SynergyStrip(game: game, compact: false)
                AugmentChips(game: game)
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: game.offer?.map(\.id))
    }
}

// MARK: - Progress

private struct RunProgress: View {
    @ObservedObject var game: Game

    var body: some View {
        HStack(spacing: 8) {
            Text("Expedition #\(game.run.number)")
                .font(Theme.font(11, .semibold))
            GeometryReader { geo in
                let w = geo.size.width
                let total = CGFloat(Game.castsPerRun)
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.08)).frame(height: 5)
                    Capsule()
                        .fill(LinearGradient(colors: [Color(hex: 0x4DA3FF), Color(hex: 0x7FDBFF)], startPoint: .leading, endPoint: .trailing))
                        .frame(width: w * CGFloat(game.run.casts) / total, height: 5)
                        .animation(.spring(response: 0.4), value: game.run.casts)
                    ForEach(Game.offerAt, id: \.self) { at in
                        let passed = game.run.casts >= at
                        Rectangle()
                            .fill(passed ? Theme.purple : Color(white: 0.18))
                            .overlay(Rectangle().stroke(Theme.purple.opacity(passed ? 0 : 0.7), lineWidth: 1))
                            .frame(width: 6, height: 6)
                            .rotationEffect(.degrees(45))
                            .position(x: w * CGFloat(at) / total, y: geo.size.height / 2)
                    }
                    Text("👑")
                        .font(.system(size: 10))
                        .shadow(color: game.bossIsNext ? .red : .clear, radius: 4)
                        .position(x: w + 4, y: geo.size.height / 2)
                }
            }
            .frame(height: 14)
            .padding(.trailing, 12)
            Text("\(game.run.casts)/\(Game.castsPerRun)")
                .font(Theme.mono(10, .semibold))
                .foregroundStyle(Theme.dim)
            if game.bossIsNext {
                Text("BOSS NEXT")
                    .font(Theme.mono(8.5, .heavy))
                    .padding(.horizontal, 5).padding(.vertical, 2)
                    .background(Capsule().fill(Color.red.opacity(0.8)))
            } else if game.run.perfectStreak > 1 {
                Text("⚡\(game.run.perfectStreak)")
                    .font(Theme.mono(10, .bold))
                    .foregroundStyle(Color(hex: Trait.combo.hex))
            }
        }
        .frame(height: 16)
    }
}

// MARK: - Offer (TFT-style pick)

private struct OfferView: View {
    @ObservedObject var game: Game
    @ObservedObject var model: DrawerModel
    let offer: [Augment]

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text("Choose an augment")
                    .font(Theme.font(10.5, .semibold))
                    .foregroundStyle(Theme.purple)
                Spacer()
                let rerollSelected = model.keyboardActive && model.cursor == offer.count
                Button {
                    game.rerollOffer()
                    UISound.play?("reroll")
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 9, weight: .bold))
                        Text(game.offerRerolled ? "Rerolled" : "Reroll")
                        if !game.offerRerolled { Text("🦪\(Game.rerollCost)").font(Theme.mono(9.5, .bold)) }
                    }
                    .font(Theme.font(10, .semibold))
                    .foregroundStyle(game.canReroll ? .white : Theme.faint)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .card(selected: rerollSelected, enabled: game.canReroll, radius: 6)
                }
                .buttonStyle(PressStyle())
                .disabled(!game.canReroll)
            }
            HStack(spacing: 6) {
                ForEach(Array(offer.enumerated()), id: \.element.id) { i, aug in
                    AugmentCard(game: game, augment: aug, index: i,
                                selected: model.keyboardActive && model.cursor == i) {
                        game.pickAugment(i)
                        model.cursor = 0
                        UISound.play?("augment")
                    }
                }
            }
        }
    }
}

private struct AugmentCard: View {
    @ObservedObject var game: Game
    let augment: Augment
    let index: Int
    let selected: Bool
    let pick: () -> Void
    @State private var hover = false
    @State private var appeared = false

    var body: some View {
        let tc = Color(hex: augment.trait.hex)
        let count = game.traitCount(augment.trait)
        Button(action: pick) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Text(augment.trait.icon).font(.system(size: 11))
                    Text(augment.name).font(Theme.font(11.5, .bold)).lineLimit(1)
                    Spacer(minLength: 0)
                    Text("\(index + 1)")
                        .font(Theme.mono(9, .bold))
                        .foregroundStyle(Theme.dim)
                        .frame(width: 14, height: 14)
                        .background(RoundedRectangle(cornerRadius: 3).stroke(Theme.faint, lineWidth: 1))
                }
                Text(augment.desc)
                    .font(Theme.font(9.5))
                    .foregroundStyle(.white.opacity(0.72))
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                Spacer(minLength: 0)
                Text("\(augment.trait.name) \(count)→\(count + 1)")
                    .font(Theme.mono(8.5, .semibold))
                    .foregroundStyle(tc.opacity(0.9))
            }
            .padding(7)
            .frame(maxWidth: .infinity, minHeight: 74, maxHeight: 74, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(LinearGradient(colors: [tc.opacity(hover ? 0.24 : 0.15), Color.white.opacity(0.03)],
                                         startPoint: .top, endPoint: .bottom))
            )
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(selected ? Theme.cursor : tc.opacity(hover ? 0.9 : 0.55), lineWidth: selected ? 1.5 : 1))
            .shadow(color: tc.opacity(hover || selected ? 0.45 : 0.15), radius: hover || selected ? 8 : 3)
            .scaleEffect(appeared ? (hover ? 1.02 : 1) : 0.9)
            .opacity(appeared ? 1 : 0)
        }
        .buttonStyle(PressStyle())
        .onHover { hover = $0 }
        .onAppear {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.7).delay(Double(index) * 0.07)) { appeared = true }
        }
    }
}

// MARK: - Synergies

private struct SynergyStrip: View {
    @ObservedObject var game: Game
    let compact: Bool

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Trait.allCases, id: \.self) { t in
                SynergyBox(trait: t, count: game.traitCount(t), tier: game.traitTier(t), compact: compact)
            }
        }
    }
}

private struct SynergyBox: View {
    let trait: Trait
    let count: Int
    let tier: Int
    let compact: Bool

    var body: some View {
        let tc = Color(hex: trait.hex)
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Text(trait.icon).font(.system(size: 10))
                Text(trait.name).font(Theme.font(10.5, .semibold))
                    .foregroundStyle(count > 0 ? .white : Theme.dim)
                Spacer(minLength: 0)
                HStack(spacing: 2) {
                    ForEach(0..<4, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 1)
                            .fill(i < count ? tc : Color.white.opacity(0.1))
                            .frame(width: 5, height: 7)
                            .padding(.trailing, i == 1 ? 2 : 0)
                    }
                }
            }
            if !compact {
                breakpoint(2, trait.synergy.two, active: tier >= 1, color: tc)
                breakpoint(4, trait.synergy.four, active: tier >= 2, color: tc)
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, compact ? 4 : 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 7).fill(tier > 0 ? tc.opacity(0.12) : Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(tier > 0 ? tc.opacity(0.6) : Theme.stroke, lineWidth: 1))
        .animation(.easeOut(duration: 0.25), value: count)
    }

    private func breakpoint(_ n: Int, _ text: String, active: Bool, color: Color) -> some View {
        HStack(spacing: 4) {
            Text("\(n)")
                .font(Theme.mono(8.5, .bold))
                .foregroundStyle(active ? .black : Theme.dim)
                .frame(width: 12, height: 12)
                .background(RoundedRectangle(cornerRadius: 3).fill(active ? color : Color.white.opacity(0.07)))
            Text(text)
                .font(Theme.font(9))
                .foregroundStyle(active ? .white : Theme.faint)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
    }
}

private struct AugmentChips: View {
    @ObservedObject var game: Game
    var body: some View {
        HStack(spacing: 5) {
            if game.run.augments.isEmpty {
                Text("No augments yet — first pick at cast \(Game.offerAt[0]).")
                    .font(Theme.font(9.5))
                    .foregroundStyle(Theme.faint)
            }
            ForEach(game.run.augments.compactMap { Augments.byID[$0] }, id: \.id) { a in
                let tc = Color(hex: a.trait.hex)
                HStack(spacing: 3) {
                    Text(a.trait.icon).font(.system(size: 9))
                    Text(a.name).font(Theme.font(9.5, .semibold))
                }
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(Capsule().fill(tc.opacity(0.15)))
                .overlay(Capsule().strokeBorder(tc.opacity(0.5), lineWidth: 1))
                .help(a.desc)
            }
            Spacer(minLength: 0)
        }
    }
}

// MARK: - Summary

private struct RunSummaryCard: View {
    let summary: RunSummary
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Text(summary.bossCaught ? "🏆" : "🌊").font(.system(size: 16))
            VStack(alignment: .leading, spacing: 1) {
                Text(summary.bossCaught ? "Expedition #\(summary.number) cleared — \(summary.bossName) landed!"
                                        : "Expedition #\(summary.number) over — \(summary.bossName) got away")
                    .font(Theme.font(10.5, .semibold))
                    .foregroundStyle(summary.bossCaught ? Theme.gold : .white)
                    .lineLimit(1)
                HStack(spacing: 10) {
                    Text("\(summary.catches) fish").foregroundStyle(Theme.dim)
                    Text("+\(fmt(summary.gold))g").foregroundStyle(Theme.gold)
                    Text("+\(summary.pearls)🦪").foregroundStyle(Theme.pearl)
                    Text("\(summary.augments.count) augments").foregroundStyle(Theme.faint)
                }
                .font(Theme.mono(9.5, .semibold))
            }
            Spacer(minLength: 0)
            Button(action: dismiss) {
                Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.dim).padding(4)
            }
            .buttonStyle(PressStyle())
        }
        .padding(.horizontal, 9).padding(.vertical, 5)
        .card(accent: summary.bossCaught ? Theme.gold.opacity(0.5) : nil, radius: 7)
    }
}
