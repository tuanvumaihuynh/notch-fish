import SwiftUI

/// Bumped whenever the peek opens so relative times are fresh.
final class PeekState: ObservableObject {
    @Published var now = Date()
    func refresh() { now = Date() }
}

/// The card that slides out under the notch on hover. Look-only: no buttons.
struct PeekView: View {
    @ObservedObject var game: Game
    @ObservedObject var state: PeekState
    @ObservedObject private var focus = FocusTimer.shared

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 14) {
                catchCard
                Spacer(minLength: 8)
                divider
                todayColumn
            }
            .padding(.horizontal, 22)
            .padding(.top, 12)

            Spacer(minLength: 0)
            footer
                .padding(.horizontal, 22)
                .padding(.bottom, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
    }

    // MARK: Last catch

    @ViewBuilder private var catchCard: some View {
        if let c = game.lastCatch {
            let s = c.species
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(RadialGradient(colors: [s.rarity.color.opacity(0.35), .white.opacity(0.03)],
                                             center: .center, startRadius: 2, endRadius: 40))
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(s.rarity.color.opacity(0.35), lineWidth: 1)
                    Image(nsImage: FishArt.image(for: s))
                        .interpolation(.none)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .padding(10)
                }
                .frame(width: 60, height: 60)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(s.name)
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .lineLimit(1)
                        if c.isNew { badge("NEW", .white, Color(nsColor: NSColor(hex: 0x4DA3FF))) }
                        if c.lucky { badge("LUCKY ×2", .black, Color(nsColor: NSColor(hex: 0xFFC94D))) }
                    }
                    HStack(spacing: 6) {
                        Text(s.rarity.name).foregroundStyle(s.rarity.color)
                        dot
                        Text(Self.weight(c.weightKg)).foregroundStyle(.white.opacity(0.6))
                        dot
                        Text(Self.relative(c.date, now: state.now)).foregroundStyle(.white.opacity(0.4))
                    }
                    .font(.system(size: 11, weight: .medium, design: .rounded))
                    Text("+\(c.gold)g")
                        .font(.system(size: 13, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(Color(nsColor: NSColor(hex: 0xFFC94D)))
                }
            }
        } else {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.white.opacity(0.05))
                    Text("🎣").font(.system(size: 26))
                }
                .frame(width: 60, height: 60)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Waiting for the first bite…")
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                    Text("Your fisher is on it. Get back to work.")
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.5))
                }
            }
        }
    }

    // MARK: Today

    private var todayColumn: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("TODAY")
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .tracking(1.2)
                .foregroundStyle(.white.opacity(0.35))
            stat("fish.fill", "\(today.catches)", "caught")
            stat("circle.hexagongrid.fill", "\(today.gold)g", "earned")
            stat("arrow.uturn.left", "\(today.misses)", "slipped")
        }
        .frame(width: 112, alignment: .leading)
    }

    private var today: DayStats {
        game.today.day == Game.dayString(state.now) ? game.today : DayStats()
    }

    private func stat(_ symbol: String, _ value: String, _ label: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(.white.opacity(0.4))
                .frame(width: 12)
            Text(value)
                .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
            Text(label)
                .font(.system(size: 11, weight: .regular, design: .rounded))
                .foregroundStyle(.white.opacity(0.45))
        }
    }

    // MARK: Footer

    @ViewBuilder private var footer: some View {
        HStack(spacing: 8) {
            if focus.isActive {
                focusStatus
            } else if let r = game.offlineReport {
                Image(systemName: "moon.zzz.fill").foregroundStyle(Color(nsColor: NSColor(hex: 0xB46BFF)))
                Text("While you were away \(String(format: "%.1f", r.hours))h · \(r.fish) fish · +\(r.gold)g")
                    .foregroundStyle(.white.opacity(0.75))
            } else {
                statusDot
                Text(statusText).foregroundStyle(.white.opacity(0.55))
            }
            Spacer()
            Text(focus.isActive ? "Click to open NotchFish" : "Start a focus session from the app")
                .foregroundStyle(.white.opacity(0.3))
        }
        .font(.system(size: 10.5, weight: .medium, design: .rounded))
    }

    private var focusColor: Color {
        Color(nsColor: NSColor(hex: focus.mode.isBreak ? 0xA78BFA : 0x4FD1E8))
    }

    private var focusStatus: some View {
        HStack(spacing: 7) {
            Image(systemName: focus.mode.isBreak ? "cup.and.saucer.fill" : "timer")
                .foregroundStyle(focusColor)
            Text(focus.mode.title).foregroundStyle(.white.opacity(0.8))
            Text(FocusTimer.format(focus.remaining))
                .font(.system(size: 10.5, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(.white)
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.1))
                Capsule().fill(focusColor)
                    .frame(width: 70 * CGFloat(min(1, max(0, focus.progress))))
            }
            .frame(width: 70, height: 3)
            if focus.paused {
                Text("paused").foregroundStyle(.white.opacity(0.4))
            } else if focus.mode == .focus {
                Text("+\(Int(FocusTimer.gameBonus * 100))% gold").foregroundStyle(Color(nsColor: NSColor(hex: 0xFFC94D)))
            }
        }
    }

    private var statusText: String {
        if game.cameraPaused { return "Paused while your camera is on" }
        if game.userPaused { return "Paused" }
        switch game.phaseKind {
        case .waiting: return "Line in the water"
        case .hooking: return "Something's biting…"
        case .lucky: return "Lucky bite! Click to double it"
        case .result: return "Re-casting…"
        }
    }

    private var statusDot: some View {
        let color: Color = game.isPaused ? .gray
            : game.phaseKind == .lucky ? Color(nsColor: NSColor(hex: 0xFFC94D)) : Color(nsColor: NSColor(hex: 0x5BD46A))
        return Circle().fill(color).frame(width: 6, height: 6)
    }

    // MARK: Bits

    private var divider: some View {
        Rectangle().fill(.white.opacity(0.08)).frame(width: 1, height: 58)
    }

    private var dot: some View {
        Circle().fill(.white.opacity(0.25)).frame(width: 2.5, height: 2.5)
    }

    private func badge(_ text: String, _ fg: Color, _ bg: Color) -> some View {
        Text(text)
            .font(.system(size: 8.5, weight: .heavy, design: .rounded))
            .tracking(0.4)
            .foregroundStyle(fg)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
    }

    static func weight(_ kg: Double) -> String {
        if kg < 1 { return "\(Int((kg * 1000).rounded())) g" }
        if kg >= 1000 { return String(format: "%.1f t", kg / 1000) }
        return String(format: kg < 10 ? "%.2f kg" : "%.1f kg", kg)
    }

    static func relative(_ date: Date, now: Date) -> String {
        let s = max(0, now.timeIntervalSince(date))
        if s < 45 { return "just now" }
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .abbreviated
        return f.localizedString(for: date, relativeTo: now)
    }
}
