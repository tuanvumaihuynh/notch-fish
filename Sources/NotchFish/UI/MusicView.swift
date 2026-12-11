import SwiftUI

/// Calm "now playing" page: pick a soundscape, play/pause, set the volume. Mouse-only.
struct MusicView: View {
    @ObservedObject private var settings = AppSettings.shared

    private var playing: Bool { MusicControl.isOn }
    /// The style shown in the hero (keeps the last real style visible when "Off" is chosen).
    private var heroStyle: AmbienceStyle { settings.ambienceStyle }

    var body: some View {
        ZStack {
            Theme.backdrop.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    PageHeader(title: "Music", subtitle: "A soundtrack for the pond. Plays quietly while you work.") {
                        EmptyView()
                    }
                    hero
                    VStack(alignment: .leading, spacing: 10) {
                        Text("SOUNDSCAPES")
                            .font(.system(size: 10, weight: .heavy, design: .rounded))
                            .tracking(1.1)
                            .foregroundStyle(Theme.tertiary)
                            .padding(.leading, 4)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 260), spacing: 14)], spacing: 14) {
                            ForEach(AmbienceStyle.allCases) { style in
                                StyleCard(style: style,
                                          selected: settings.ambienceStyle == style,
                                          playing: playing && settings.ambienceStyle == style) {
                                    withAnimation(.snappy) { MusicControl.select(style) }
                                }
                            }
                        }
                    }
                    Text("Every note is generated on your Mac — no streaming, no files, no ads.")
                        .font(Theme.label(11, .regular))
                        .foregroundStyle(Theme.tertiary)
                        .padding(.leading, 4)
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 24)
                .frame(maxWidth: 900, alignment: .leading)
            }
            .scrollIndicators(.never)
        }
    }

    // MARK: Hero

    private var hero: some View {
        HStack(alignment: .center, spacing: 26) {
            Artwork(style: heroStyle, playing: playing, size: 196)

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 6) {
                    if playing { EQBars(color: Theme.accent, count: 3, maxHeight: 10, barWidth: 2) }
                    Text(playing ? "NOW PLAYING" : (heroStyle == .off ? "MUSIC OFF" : "PAUSED"))
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .tracking(1.2)
                        .foregroundStyle(playing ? Theme.accent : Theme.tertiary)
                }
                Text(heroStyle == .off ? "Silence" : heroStyle.title)
                    .font(Theme.title(34))
                    .foregroundStyle(.white)
                    .contentTransition(.opacity)
                Text(heroStyle.blurb)
                    .font(Theme.label(13, .regular))
                    .foregroundStyle(Theme.secondary)

                HStack(spacing: 16) {
                    PlayButton(playing: playing) { withAnimation(.snappy) { MusicControl.togglePlay() } }
                    VolumeRow(value: $settings.ambienceVolume, enabled: heroStyle != .off)
                }
                .padding(.top, 6)

                if !settings.soundOn {
                    Label("Sound is off in Settings — pressing play turns it back on.", systemImage: "speaker.slash")
                        .font(Theme.label(11, .medium))
                        .foregroundStyle(Color(hex: 0xFFB86B))
                }
            }
            Spacer(minLength: 0)
        }
        .padding(22)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.card)
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(RadialGradient(colors: [Color(hex: heroStyle.palette.0).opacity(playing ? 0.22 : 0.10), .clear],
                                         center: .topLeading, startRadius: 10, endRadius: 420))
            }
        )
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Theme.stroke, lineWidth: 0.6))
        .animation(.easeInOut(duration: 0.35), value: heroStyle)
        .animation(.easeInOut(duration: 0.35), value: playing)
    }
}

// MARK: - Pieces

/// Gradient artwork with a big symbol and a gentle visualizer when playing.
struct Artwork: View {
    let style: AmbienceStyle
    let playing: Bool
    var size: CGFloat = 196
    @Environment(\.animationsLive) private var live

    var body: some View {
        let (a, b) = style.palette
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.12, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: a), Color(hex: b)], startPoint: .topLeading, endPoint: .bottomTrailing))
            // Soft moving glow.
            TimelineView(.animation(minimumInterval: 1 / 20, paused: !playing || !live)) { ctx in
                let t = ctx.date.timeIntervalSinceReferenceDate
                Circle()
                    .fill(Color.white.opacity(0.16))
                    .frame(width: size * 0.7, height: size * 0.7)
                    .blur(radius: size * 0.16)
                    .offset(x: CGFloat(sin(t * 0.4)) * size * 0.14, y: CGFloat(cos(t * 0.33)) * size * 0.1 - size * 0.12)
            }
            Image(systemName: style.symbol)
                .font(.system(size: size * 0.3, weight: .semibold))
                .foregroundStyle(.white.opacity(0.92))
                .shadow(color: .black.opacity(0.25), radius: 8, y: 4)
                .offset(y: -size * 0.08)
            VStack {
                Spacer()
                EQBars(color: .white.opacity(0.85), count: 14, maxHeight: size * 0.16, barWidth: size * 0.022,
                       spacing: size * 0.018, paused: !playing)
                    .padding(.bottom, size * 0.1)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.12, style: .continuous))
        .shadow(color: Color(hex: a).opacity(playing ? 0.45 : 0.15), radius: playing ? 26 : 10, y: 8)
        .saturation(style == .off ? 0.2 : 1)
    }
}

/// Animated equalizer bars (purely decorative; not driven by audio analysis).
struct EQBars: View {
    var color: Color
    var count = 3
    var maxHeight: CGFloat = 10
    var barWidth: CGFloat = 2
    var spacing: CGFloat? = nil
    var paused = false
    @Environment(\.animationsLive) private var live

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 24, paused: paused || !live)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            HStack(alignment: .bottom, spacing: spacing ?? barWidth * 0.9) {
                ForEach(0..<count, id: \.self) { i in
                    let phase = Double(i) * 1.7
                    let v = paused ? 0.18
                        : 0.25 + 0.75 * abs(sin(t * (2.1 + Double(i % 4) * 0.55) + phase) * cos(t * 0.9 + phase * 0.5))
                    Capsule()
                        .fill(color)
                        .frame(width: barWidth, height: max(barWidth, maxHeight * CGFloat(v)))
                }
            }
            .frame(height: maxHeight, alignment: .bottom)
        }
    }
}

private struct PlayButton: View {
    let playing: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: playing ? "pause.fill" : "play.fill")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Theme.ink)
                .offset(x: playing ? 0 : 2)
                .frame(width: 54, height: 54)
                .background(Circle().fill(LinearGradient(colors: [Color(hex: 0x8BEAF7), Theme.accent],
                                                         startPoint: .top, endPoint: .bottom)))
                .shadow(color: Theme.accent.opacity(hovering ? 0.55 : 0.3), radius: hovering ? 14 : 8, y: 3)
                .scaleEffect(hovering ? 1.05 : 1)
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hovering = h } }
        .help(playing ? "Pause" : "Play")
    }
}

private struct VolumeRow: View {
    @Binding var value: Double
    var enabled: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "speaker.fill").font(.system(size: 11)).foregroundStyle(Theme.tertiary)
            Slider(value: $value, in: 0...1)
                .frame(width: 200)
                .disabled(!enabled)
            Image(systemName: "speaker.wave.3.fill").font(.system(size: 11)).foregroundStyle(Theme.tertiary)
            Text("\(Int(value * 100))%")
                .font(Theme.label(11.5, .semibold))
                .monospacedDigit()
                .foregroundStyle(Theme.secondary)
                .frame(width: 38, alignment: .leading)
        }
    }
}

private struct StyleCard: View {
    let style: AmbienceStyle
    let selected: Bool
    let playing: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        let (a, b) = style.palette
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                ZStack(alignment: .bottomLeading) {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(LinearGradient(colors: [Color(hex: a), Color(hex: b)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    Image(systemName: style.symbol)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    if playing {
                        EQBars(color: .white.opacity(0.9), count: 4, maxHeight: 12, barWidth: 2.5)
                            .padding(9)
                    }
                }
                .frame(height: 74)
                .saturation(style == .off ? 0.25 : 1)

                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(style.title).font(Theme.label(13.5, .bold)).foregroundStyle(.white)
                        Spacer()
                        if selected {
                            Image(systemName: playing ? "speaker.wave.2.fill" : "checkmark.circle.fill")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Theme.accent)
                        }
                    }
                    Text(style.blurb)
                        .font(Theme.label(11, .regular))
                        .foregroundStyle(Theme.secondary)
                        .lineLimit(2, reservesSpace: true)
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(selected ? Theme.accent.opacity(0.10) : (hovering ? Theme.cardHover : Theme.card)))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(selected ? Theme.accent.opacity(0.5) : Theme.stroke, lineWidth: selected ? 1.2 : 0.6))
            .scaleEffect(hovering ? 1.015 : 1)
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hovering = h } }
    }
}
