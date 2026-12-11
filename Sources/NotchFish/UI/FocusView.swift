import SwiftUI

/// Pomodoro sessions with a soundscape. The fisher earns a gold bonus while you focus.
struct FocusView: View {
    @ObservedObject var game: Game
    @ObservedObject private var focus = FocusTimer.shared
    @ObservedObject private var settings = AppSettings.shared

    static let teal = Color(hex: 0x4FD1E8)
    static let violet = Color(hex: 0xA78BFA)

    var body: some View {
        ZStack {
            Theme.backdrop.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    PageHeader(title: "Focus",
                               subtitle: "Pomodoro sessions with a soundscape. The fisher keeps working too.") {
                        BonusPill(active: focus.isFocusing)
                    }

                    HStack(alignment: .top, spacing: 18) {
                        TimerCard(focus: focus, settings: settings)
                            .frame(maxWidth: .infinity)
                        VStack(spacing: 18) {
                            TodayCard(focus: focus)
                            PresetCard(settings: settings)
                        }
                        .frame(width: 270)
                    }

                    SoundscapeSection(settings: settings, focus: focus)
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 24)
                .frame(maxWidth: 900, alignment: .leading)
            }
            .scrollIndicators(.never)
        }
        .toggleStyle(.switch)
    }
}

// MARK: - Timer

private struct TimerCard: View {
    @ObservedObject var focus: FocusTimer
    @ObservedObject var settings: AppSettings

    private var color: Color {
        switch focus.mode {
        case .focus: return FocusView.teal
        case .shortBreak, .longBreak: return FocusView.violet
        case .idle: return Color.white.opacity(0.35)
        }
    }

    private var displaySeconds: Double {
        focus.isActive ? focus.remaining : Double(settings.focusMinutes * 60)
    }

    private var caption: String {
        switch focus.mode {
        case .idle: return "Ready when you are"
        case .focus: return focus.paused ? "Paused" : "Deep work · +\(Int(FocusTimer.gameBonus * 100))% gold"
        case .shortBreak: return focus.paused ? "Paused" : "Stretch, sip some water"
        case .longBreak: return focus.paused ? "Paused" : "Step away for a bit"
        }
    }

    var body: some View {
        VStack(spacing: 22) {
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.06), lineWidth: 12)
                Circle()
                    .trim(from: 0, to: max(0.0001, focus.progress))
                    .stroke(
                        AngularGradient(colors: [color.opacity(0.55), color], center: .center,
                                        startAngle: .degrees(0), endAngle: .degrees(360 * max(0.01, focus.progress))),
                        style: StrokeStyle(lineWidth: 12, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .shadow(color: color.opacity(focus.isActive ? 0.45 : 0), radius: 10)
                    .animation(.linear(duration: 0.35), value: focus.progress)
                VStack(spacing: 6) {
                    Text(focus.mode == .idle ? "FOCUS" : focus.mode.title.uppercased())
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .tracking(1.6)
                        .foregroundStyle(color)
                    Text(FocusTimer.format(displaySeconds))
                        .font(.system(size: 56, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .contentTransition(.numericText(countsDown: true))
                        .animation(.snappy(duration: 0.25), value: Int(displaySeconds.rounded(.up)))
                    Text(caption)
                        .font(Theme.label(12, .medium))
                        .foregroundStyle(Theme.secondary)
                }
            }
            .frame(width: 240, height: 240)
            .opacity(focus.paused ? 0.7 : 1)
            .animation(.easeInOut(duration: 0.25), value: focus.paused)

            HStack(spacing: 10) {
                if focus.isActive {
                    SecondaryButton(title: "Stop", symbol: "stop.fill") { withAnimation { focus.stop() } }
                }
                PrimaryButton(title: primaryTitle, symbol: primarySymbol, color: focus.mode.isBreak ? FocusView.violet : FocusView.teal) {
                    withAnimation(.snappy) {
                        if focus.isActive { focus.togglePause() } else { focus.startFocus() }
                    }
                }
                if focus.isActive {
                    SecondaryButton(title: focus.mode.isBreak ? "Skip break" : "Finish", symbol: "forward.end.fill") {
                        withAnimation { focus.skip() }
                    }
                }
            }
            .animation(.snappy, value: focus.isActive)
        }
        .padding(.vertical, 30)
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity)
        .card(radius: 20, hoverable: false)
    }

    private var primaryTitle: String {
        if !focus.isActive { return "Start focus" }
        return focus.paused ? "Resume" : "Pause"
    }
    private var primarySymbol: String {
        if !focus.isActive { return "play.fill" }
        return focus.paused ? "play.fill" : "pause.fill"
    }
}

private struct PrimaryButton: View {
    let title: String
    let symbol: String
    let color: Color
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: symbol).font(.system(size: 12, weight: .bold))
                Text(title).font(Theme.label(13.5, .bold))
            }
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 22)
            .padding(.vertical, 11)
            .background(Capsule().fill(LinearGradient(colors: [color.opacity(0.95), color.opacity(0.75)],
                                                      startPoint: .top, endPoint: .bottom)))
            .shadow(color: color.opacity(hovering ? 0.5 : 0.3), radius: hovering ? 12 : 8, y: 2)
            .scaleEffect(hovering ? 1.03 : 1)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hovering = h } }
    }
}

private struct SecondaryButton: View {
    let title: String
    let symbol: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 10, weight: .bold))
                Text(title).font(Theme.label(12.5, .semibold))
            }
            .foregroundStyle(.white.opacity(hovering ? 0.95 : 0.75))
            .padding(.horizontal, 15)
            .padding(.vertical, 10)
            .background(Capsule().fill(Color.white.opacity(hovering ? 0.1 : 0.06)))
            .overlay(Capsule().strokeBorder(Theme.stroke, lineWidth: 0.6))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hovering = h } }
        .transition(.opacity.combined(with: .scale(scale: 0.9)))
    }
}

// MARK: - Today

private struct TodayCard: View {
    @ObservedObject var focus: FocusTimer

    private var filledDots: Int {
        let n = focus.completedToday % FocusTimer.longBreakEvery
        return (n == 0 && focus.completedToday > 0) ? FocusTimer.longBreakEvery : n
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            label("TODAY")
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(focus.completedToday)")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .foregroundStyle(.white)
                Text(focus.completedToday == 1 ? "session" : "sessions")
                    .font(Theme.label(13, .medium))
                    .foregroundStyle(Theme.secondary)
            }
            HStack(spacing: 6) {
                ForEach(0..<FocusTimer.longBreakEvery, id: \.self) { i in
                    Circle()
                        .fill(i < filledDots ? FocusView.teal : Color.white.opacity(0.1))
                        .frame(width: 9, height: 9)
                        .shadow(color: i < filledDots ? FocusView.teal.opacity(0.5) : .clear, radius: 4)
                }
                Text("long break after \(FocusTimer.longBreakEvery)")
                    .font(Theme.label(11, .regular))
                    .foregroundStyle(Theme.tertiary)
                    .padding(.leading, 4)
            }
            Divider().overlay(Color.white.opacity(0.06))
            HStack(spacing: 6) {
                Image(systemName: "clock").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.secondary)
                Text("\(Int(focus.focusedSecondsToday / 60)) min focused")
                    .font(Theme.label(12.5, .medium)).foregroundStyle(.white.opacity(0.85))
            }
            HStack(spacing: 6) {
                Coin(size: 11)
                Text("+\(Int(FocusTimer.gameBonus * 100))% gold while focusing")
                    .font(Theme.label(12.5, .medium)).foregroundStyle(.white.opacity(0.85))
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(radius: 16, hoverable: false)
    }
}

// MARK: - Presets

private struct PresetCard: View {
    @ObservedObject var settings: AppSettings

    private let presets: [(Int, Int, String)] = [(25, 5, "Classic"), (50, 10, "Deep"), (15, 3, "Sprint")]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            label("RHYTHM")
            HStack(spacing: 8) {
                ForEach(presets, id: \.0) { p in
                    PresetChip(focus: p.0, rest: p.1, name: p.2,
                               selected: settings.focusMinutes == p.0 && settings.breakMinutes == p.1) {
                        withAnimation(.snappy) {
                            settings.focusMinutes = p.0
                            settings.breakMinutes = p.1
                        }
                    }
                }
            }
            Toggle(isOn: $settings.autoContinue) {
                Text("Auto-start next focus").font(Theme.label(12.5, .medium)).foregroundStyle(.white.opacity(0.85))
            }
            .controlSize(.small)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(radius: 16, hoverable: false)
    }
}

private struct PresetChip: View {
    let focus: Int
    let rest: Int
    let name: String
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Text("\(focus)/\(rest)")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(selected ? .white : .white.opacity(0.8))
                Text(name)
                    .font(Theme.label(10, .medium))
                    .foregroundStyle(selected ? FocusView.teal : Theme.tertiary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(selected ? FocusView.teal.opacity(0.14) : Color.white.opacity(hovering ? 0.07 : 0.04)))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(selected ? FocusView.teal.opacity(0.45) : Theme.stroke, lineWidth: 0.8))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(.easeOut(duration: 0.12)) { hovering = h } }
    }
}

// MARK: - Soundscape

private struct SoundscapeSection: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var focus: FocusTimer

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                label("SOUNDSCAPE")
                Spacer()
                Text(settings.ambienceAlways ? "Playing all the time"
                     : (focus.isFocusing ? "Playing during this focus" : "Plays during focus sessions"))
                    .font(Theme.label(11, .medium))
                    .foregroundStyle(Theme.tertiary)
            }
            HStack(spacing: 12) {
                ForEach(AmbienceStyle.allCases) { style in
                    SoundscapeCard(style: style, selected: settings.ambienceStyle == style) {
                        withAnimation(.snappy) { settings.ambienceStyle = style }
                    }
                }
            }
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Image(systemName: "speaker.fill").font(.system(size: 11)).foregroundStyle(Theme.secondary)
                    Slider(value: $settings.ambienceVolume, in: 0...1)
                        .disabled(settings.ambienceStyle == .off)
                    Image(systemName: "speaker.wave.3.fill").font(.system(size: 11)).foregroundStyle(Theme.secondary)
                    Text("\(Int(settings.ambienceVolume * 100))%")
                        .font(Theme.label(12, .semibold)).monospacedDigit()
                        .foregroundStyle(.white.opacity(0.8))
                        .frame(width: 40, alignment: .trailing)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                Rectangle().fill(Color.white.opacity(0.06)).frame(height: 0.6)
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Play soundscape outside focus").font(Theme.label(13, .semibold)).foregroundStyle(.white)
                        Text("Keep the vibe going between sessions.")
                            .font(Theme.label(11.5, .regular)).foregroundStyle(Theme.secondary)
                    }
                    Spacer()
                    Toggle("", isOn: $settings.ambienceAlways).labelsHidden()
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
            }
            .card(radius: 14, hoverable: false)
        }
    }
}

private struct SoundscapeCard: View {
    let style: AmbienceStyle
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    private var blurb: String {
        switch style {
        case .lofi: return "Warm chords, vinyl dust"
        case .rain: return "Soft rain on the dock"
        case .pond: return "Crickets & lapping water"
        case .off: return "Just the splashes"
        }
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: style.symbol)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(selected ? FocusView.teal : Theme.secondary)
                        .frame(width: 32, height: 32)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill((selected ? FocusView.teal : Color.white).opacity(selected ? 0.14 : 0.06)))
                    Spacer()
                    if style != .off {
                        Button { AudioHooks.previewAmbience?(style) } label: {
                            Image(systemName: "play.fill")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(.white.opacity(0.8))
                                .frame(width: 24, height: 24)
                                .background(Circle().fill(Color.white.opacity(hovering ? 0.12 : 0.07)))
                        }
                        .buttonStyle(.plain)
                        .help("Preview")
                    }
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(style.title).font(Theme.label(13.5, .bold)).foregroundStyle(.white)
                    Text(blurb).font(Theme.label(11, .regular)).foregroundStyle(Theme.secondary).lineLimit(1)
                }
            }
            .padding(13)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(selected ? FocusView.teal.opacity(0.09) : (hovering ? Theme.cardHover : Theme.card)))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(selected ? FocusView.teal.opacity(0.5) : Theme.stroke, lineWidth: selected ? 1 : 0.6))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hovering = h } }
    }
}

// MARK: - Bits

private struct BonusPill: View {
    let active: Bool
    var body: some View {
        HStack(spacing: 6) {
            Coin(size: 12)
            Text(active ? "+\(Int(FocusTimer.gameBonus * 100))% gold active" : "+\(Int(FocusTimer.gameBonus * 100))% gold while focusing")
                .font(Theme.label(12, .semibold))
                .foregroundStyle(active ? Theme.gold : .white.opacity(0.7))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Capsule().fill(Theme.gold.opacity(active ? 0.14 : 0.05)))
        .overlay(Capsule().strokeBorder(Theme.gold.opacity(active ? 0.4 : 0.15), lineWidth: 0.6))
        .animation(.easeInOut(duration: 0.3), value: active)
    }
}

private func label(_ text: String) -> some View {
    Text(text)
        .font(.system(size: 10, weight: .heavy, design: .rounded))
        .tracking(1.1)
        .foregroundStyle(Theme.tertiary)
}
