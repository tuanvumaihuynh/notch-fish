import SwiftUI

/// The expandable drawer under the notch strip.
struct DrawerView: View {
    @ObservedObject var game: Game
    @ObservedObject var model: DrawerModel
    static let preferredHeight: CGFloat = 212

    var body: some View {
        VStack(spacing: 0) {
            DrawerHeader(game: game, model: model)
                .padding(.horizontal, 12)
                .padding(.top, 6)
            if let report = game.offlineReport {
                OfflineBanner(report: report) {
                    withAnimation(.easeOut(duration: 0.2)) { game.offlineReport = nil }
                }
                .padding(.horizontal, 12)
                .padding(.top, 5)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
            Group {
                switch model.tab {
                case .shop: ShopTab(game: game, model: model)
                case .expedition: ExpeditionTab(game: game, model: model)
                case .gacha: GachaTab(game: game, model: model)
                case .dex: DexTab(game: game)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(.horizontal, 12)
            .padding(.top, 6)
            DrawerFooter(model: model)
                .padding(.horizontal, 12)
                .padding(.bottom, 6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.bg)
        .foregroundStyle(.white)
        .font(Theme.font(11))
        .environment(\.colorScheme, .dark)
        .onChange(of: model.expanded) { _, expanded in
            if expanded && game.offer != nil { model.tab = .expedition; model.cursor = 0 }
        }
        .onChange(of: game.offer?.map(\.id)) { _, ids in
            if ids != nil && model.expanded { model.tab = .expedition; model.cursor = 0 }
        }
    }
}

// MARK: - Header

private struct DrawerHeader: View {
    @ObservedObject var game: Game
    @ObservedObject var model: DrawerModel
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 4) {
            ForEach(DrawerTab.allCases) { tab in
                Button {
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) { model.tab = tab; model.cursor = 0 }
                    UISound.play?("tab")
                } label: {
                    HStack(spacing: 4) {
                        Text(tab.title)
                            .font(Theme.font(11, model.tab == tab ? .semibold : .medium))
                            .foregroundStyle(model.tab == tab ? .white : Theme.dim)
                        if tab == .expedition && game.offer != nil { PulseBadge() }
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background {
                        if model.tab == tab {
                            Capsule().fill(Color.white.opacity(0.12))
                                .matchedGeometryEffect(id: "tab", in: ns)
                        }
                    }
                }
                .buttonStyle(PressStyle())
            }
            Spacer(minLength: 6)
            HStack(spacing: 10) {
                if game.isPaused {
                    Label(game.cameraPaused ? "Camera on" : "Paused", systemImage: game.cameraPaused ? "video.fill" : "pause.fill")
                        .font(Theme.font(10, .semibold))
                        .foregroundStyle(.orange)
                        .labelStyle(.titleAndIcon)
                }
                Text(game.isNight ? "🌙" : "☀️").font(.system(size: 11))
                    .help(game.isNight ? "Night fish are biting" : "Daytime waters")
                CurrencyPill(icon: "●", value: game.gold, color: Theme.gold)
                CurrencyPill(icon: "🦪", value: game.pearls, color: Theme.pearl)
            }
        }
        .frame(height: 24)
    }
}

private struct CurrencyPill: View {
    let icon: String
    let value: Int
    let color: Color
    var body: some View {
        HStack(spacing: 3) {
            Text(icon).font(.system(size: icon == "●" ? 8 : 10)).foregroundStyle(color)
            Text(fmt(value))
                .font(Theme.mono(11, .bold))
                .foregroundStyle(color)
                .contentTransition(.numericText(value: Double(value)))
                .animation(.snappy, value: value)
        }
    }
}

private struct OfflineBanner: View {
    let report: OfflineReport
    let dismiss: () -> Void
    var body: some View {
        HStack(spacing: 8) {
            Text("🪣")
            (Text("While you were away (\(String(format: "%.1f", report.hours))h): ")
                .foregroundColor(Theme.dim)
             + Text("+\(fmt(report.gold))g").foregroundColor(Theme.gold).bold()
             + Text(" from \(report.fish) fish").foregroundColor(Theme.dim))
                .font(Theme.font(10.5))
            Spacer()
            Button(action: dismiss) {
                Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.dim)
                    .padding(4)
            }
            .buttonStyle(PressStyle())
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .card(accent: Theme.gold.opacity(0.4), radius: 7)
    }
}

// MARK: - Footer

private struct DrawerFooter: View {
    @ObservedObject var model: DrawerModel
    var body: some View {
        HStack(spacing: 0) {
            Text(model.keyboardActive
                 ? "⎵ reel · ↑↓ select · ⏎ use · 1-3 pick · R reroll · ←→ tabs · ⎋ close"
                 : "⌃⌥F focus · 1-3 pick · ←→ tabs · ⎋ close")
                .font(Theme.mono(9))
                .foregroundStyle(model.keyboardActive ? Theme.cursor.opacity(0.8) : Theme.faint)
            Spacer()
            if model.keyboardActive {
                HStack(spacing: 4) {
                    Circle().fill(Theme.cursor).frame(width: 5, height: 5)
                    Text("KEYBOARD").font(Theme.mono(8.5, .bold)).foregroundStyle(Theme.cursor)
                }
            }
        }
        .frame(height: 12)
    }
}

// MARK: - Keyboard

extension DrawerModel {
    /// Number of keyboard-selectable items in the current tab.
    func itemCount(game: Game) -> Int {
        switch tab {
        case .shop: return UpgradeKind.allCases.count
        case .expedition: return game.offer.map { $0.count + 1 } ?? 0   // augments + reroll
        case .gacha: return 2 + Gacha.items.count                        // pull x1, pull x10, items
        case .dex: return 0
        }
    }

    /// Returns true if the key was handled.
    func handle(_ key: DrawerKey, game: Game) -> Bool {
        let tabs = DrawerTab.allCases
        let idx = tabs.firstIndex(of: tab) ?? 0
        switch key {
        case .left:
            tab = tabs[(idx - 1 + tabs.count) % tabs.count]; cursor = 0; UISound.play?("tab")
        case .right, .tab:
            tab = tabs[(idx + 1) % tabs.count]; cursor = 0; UISound.play?("tab")
        case .up:
            let n = itemCount(game: game)
            guard n > 0 else { return true }
            cursor = (cursor - 1 + n) % n
        case .down:
            let n = itemCount(game: game)
            guard n > 0 else { return true }
            cursor = (cursor + 1) % n
        case .enter:
            activate(game: game)
        case .number(let n):
            guard let offer = game.offer, (1...offer.count).contains(n) else { return false }
            tab = .expedition
            game.pickAugment(n - 1)
            cursor = 0
            UISound.play?("augment")
        case .reroll:
            guard game.canReroll else { return false }
            game.rerollOffer()
            UISound.play?("reroll")
        case .space:
            game.press()
        case .escape:
            requestClose?()
        }
        return true
    }

    private func activate(game: Game) {
        switch tab {
        case .shop:
            let kinds = UpgradeKind.allCases
            guard kinds.indices.contains(cursor) else { return }
            let k = kinds[cursor]
            if game.canBuy(k) { game.buy(k); UISound.play?("buy") }
        case .expedition:
            guard let offer = game.offer else { return }
            if cursor < offer.count {
                game.pickAugment(cursor); cursor = 0; UISound.play?("augment")
            } else if game.canReroll {
                game.rerollOffer(); UISound.play?("reroll")
            }
        case .gacha:
            if cursor == 0 { GachaTab.doPull(1, game: game) }
            else if cursor == 1 { GachaTab.doPull(10, game: game) }
            else {
                let i = cursor - 2
                guard Gacha.items.indices.contains(i) else { return }
                if game.stars(Gacha.items[i].id) > 0 { game.equip(Gacha.items[i].id); UISound.play?("equip") }
            }
        case .dex:
            break
        }
    }
}
