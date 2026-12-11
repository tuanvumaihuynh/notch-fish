import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// Calm "now playing" page: pick a soundscape, play/pause, set the volume. Mouse-only.
struct MusicView: View {
    @ObservedObject private var settings = AppSettings.shared
    @ObservedObject private var music = MusicPlayer.shared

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
                    if music.otherAppPlaying && settings.musicPlaying && settings.ambienceStyle != .off {
                        Label("Paused while Spotify or Apple Music is playing. It resumes when they stop.",
                              systemImage: "headphones")
                            .font(Theme.label(11.5, .medium))
                            .foregroundStyle(Color(hex: 0xFFB86B))
                            .padding(.leading, 4)
                    }
                    if settings.ambienceStyle.isPlaylist {
                        PlaylistPanel(style: settings.ambienceStyle)
                    }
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
                    Text("Lo-fi, Rain and Night pond are generated on your Mac. YouTube links play through yt-dlp.")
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
                Text(heroStyle == .off ? "Silence" : (heroStyle.isPlaylist ? (music.nowPlaying?.title ?? heroStyle.title) : heroStyle.title))
                    .font(Theme.title(heroStyle.isPlaylist && music.nowPlaying != nil ? 24 : 34))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .contentTransition(.opacity)
                Text(heroStyle.isPlaylist && music.nowPlaying != nil ? heroStyle.title : heroStyle.blurb)
                    .font(Theme.label(13, .regular))
                    .foregroundStyle(Theme.secondary)

                HStack(spacing: 16) {
                    if heroStyle.isPlaylist {
                        SkipButton(symbol: "backward.fill") { music.previous() }
                    }
                    PlayButton(playing: playing) { withAnimation(.snappy) { MusicControl.togglePlay() } }
                    if heroStyle.isPlaylist {
                        SkipButton(symbol: "forward.fill") { music.next() }
                    }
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

private struct SkipButton: View {
    let symbol: String
    let action: () -> Void
    @State private var hovering = false
    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(.white.opacity(hovering ? 1 : 0.75))
                .frame(width: 34, height: 34)
                .background(Circle().fill(Theme.card))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

/// Track list for My Music (files / folders) and YouTube (pasted links, playlists expand).
private struct PlaylistPanel: View {
    let style: AmbienceStyle
    @ObservedObject private var music = MusicPlayer.shared
    @State private var link = ""
    @State private var dropping = false

    private var tracks: [Track] { music.queue(style) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Text(style == .mine ? "MY MUSIC" : "YOUTUBE")
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .tracking(1.1)
                    .foregroundStyle(Theme.tertiary)
                Text("\(tracks.count) song\(tracks.count == 1 ? "" : "s")")
                    .font(Theme.label(11, .regular))
                    .foregroundStyle(Theme.tertiary)
                Spacer()
                if music.busy { ProgressView().controlSize(.small) }
                if style == .mine, !tracks.isEmpty {
                    Button("Clear") { music.clear(style) }
                        .buttonStyle(.link)
                        .font(Theme.label(11.5, .medium))
                }
            }
            if style == .mine { fileControls } else { youtubeSummary }
            if let s = music.status {
                Text(s).font(Theme.label(11.5, .medium)).foregroundStyle(Color(hex: 0xFFB86B))
            }
            if style == .mine, !tracks.isEmpty {
                VStack(spacing: 2) {
                    ForEach(Array(tracks.enumerated()), id: \.element.id) { i, t in
                        TrackRow(index: i + 1, track: t, current: music.nowPlaying == t,
                                 play: { music.play(t, in: style) }, remove: { music.remove(t) })
                            .contextMenu { TrackMenu(track: t, play: { music.play(t, in: style) }) }
                    }
                }
            }
        }
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(dropping ? Theme.accent : Theme.stroke, lineWidth: dropping ? 1.5 : 0.6))
        .onDrop(of: [.fileURL], isTargeted: $dropping) { providers in
            guard style == .mine else { return false }
            for p in providers {
                _ = p.loadObject(ofClass: URL.self) { url, _ in
                    if let url { DispatchQueue.main.async { music.addFiles([url]) } }
                }
            }
            return true
        }
    }

    private var fileControls: some View {
        HStack(spacing: 10) {
            Button {
                let panel = NSOpenPanel()
                panel.canChooseFiles = true
                panel.canChooseDirectories = true
                panel.allowsMultipleSelection = true
                panel.allowedContentTypes = [.audio, .folder]
                panel.prompt = "Add"
                if panel.runModal() == .OK { music.addFiles(panel.urls) }
            } label: { Label("Add Songs or Folder…", systemImage: "plus") }
            Text("or drop files here").font(Theme.label(11, .regular)).foregroundStyle(Theme.tertiary)
        }
        .controlSize(.regular)
    }

    /// YouTube on the Music page stays small: what's playing next + a button to the library window.
    @ViewBuilder private var youtubeSummary: some View {
        if !music.ytdlpInstalled {
            HelperCard()
        } else {
            let q = music.queue(.youtube)
            let cur = music.nowPlaying.flatMap { q.firstIndex(of: $0) } ?? -1
            let upNext = q.isEmpty ? [] : (1...min(5, q.count)).map { q[(cur + $0 + q.count) % q.count] }
            HStack(spacing: 10) {
                Button { YouTubeLibraryController.shared.show() } label: {
                    Label("Open YouTube Library", systemImage: "rectangle.stack.badge.play")
                }
                .buttonStyle(.borderedProminent)
                Text("Add links, pick playlists and songs, manage downloads.")
                    .font(Theme.label(11, .regular)).foregroundStyle(Theme.tertiary)
            }
            if !upNext.isEmpty {
                Text("UP NEXT")
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .tracking(1.1)
                    .foregroundStyle(Theme.tertiary)
                    .padding(.top, 4)
                VStack(spacing: 2) {
                    ForEach(Array(upNext.enumerated()), id: \.offset) { i, t in
                        TrackRow(index: i + 1, track: t, current: false,
                                 play: { music.play(t, in: .youtube) }, remove: { music.remove(t) })
                            .contextMenu { TrackMenu(track: t, play: { music.play(t, in: .youtube) }) }
                    }
                }
            }
        }
    }

    private func add() {
        music.addLink(link)
        link = ""
    }
}

struct TrackRow: View {
    let index: Int
    let track: Track
    let current: Bool
    let play: () -> Void
    let remove: () -> Void
    @State private var hovering = false
    @ObservedObject private var music = MusicPlayer.shared

    var body: some View {
        HStack(spacing: 10) {
            Group {
                if current { EQBars(color: Theme.accent, count: 3, maxHeight: 10, barWidth: 2) }
                else { Text("\(index)").monospacedDigit() }
            }
            .frame(width: 22)
            .font(Theme.label(11, .medium))
            .foregroundStyle(Theme.tertiary)
            Text(track.title)
                .font(Theme.label(12.5, current ? .bold : .regular))
                .foregroundStyle(current ? Theme.accent : .white.opacity(0.85))
                .lineLimit(1)
            Spacer()
            if !track.isFile {
                if music.isDownloading(track) {
                    ProgressView().controlSize(.mini).help("Downloading…")
                } else if music.isDownloaded(track) {
                    Image(systemName: "arrow.down.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.accent.opacity(0.8))
                        .help("Downloaded — plays instantly. Right-click to delete.")
                }
            }
            if hovering {
                Button(action: remove) { Image(systemName: "xmark") }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.tertiary)
                    .help("Remove")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 8).fill(hovering ? Theme.cardHover : .clear))
        .contentShape(Rectangle())
        .onTapGesture(count: 2, perform: play)
        .onHover { hovering = $0 }
        .help("Double-click to play · right-click for more")
    }
}

/// Shown on the YouTube source until the yt-dlp helper is available: says what gets downloaded, from where.
struct HelperCard: View {
    @ObservedObject private var music = MusicPlayer.shared

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: 0xFF4B4B), Color(hex: 0x5A1028)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                Image(systemName: "puzzlepiece.extension.fill")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: 58, height: 58)

            VStack(alignment: .leading, spacing: 8) {
                Text("YouTube needs a small helper")
                    .font(Theme.label(15, .bold))
                    .foregroundStyle(.white)
                Text("NotchFish plays YouTube through yt-dlp, a free open-source tool. It isn't bundled with the app, so it's downloaded once when you turn this on.")
                    .font(Theme.label(12, .regular))
                    .foregroundStyle(Theme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 4) {
                    fact("arrow.down.circle", "About 35 MB, from the official yt-dlp releases on GitHub")
                    fact("folder", "Kept in ~/Library/Application Support/NotchFish/bin")
                    fact("music.note", "Songs you play are saved to a cache you can manage here")
                    fact("trash", "Remove it any time from this page")
                }
                .padding(.top, 2)

                if let p = music.installProgress {
                    HStack(spacing: 10) {
                        ProgressView(value: p).frame(width: 220)
                        Text("\(Int(p * 100))%")
                            .font(Theme.label(11.5, .semibold)).monospacedDigit()
                            .foregroundStyle(Theme.secondary)
                    }
                    .padding(.top, 4)
                } else {
                    HStack(spacing: 12) {
                        Button { music.installYTDLP() } label: {
                            Label("Download yt-dlp", systemImage: "arrow.down.circle.fill")
                        }
                        .buttonStyle(.borderedProminent)
                        Link("What is yt-dlp?", destination: URL(string: "https://github.com/yt-dlp/yt-dlp")!)
                            .font(Theme.label(11.5, .medium))
                    }
                    .padding(.top, 4)
                    Text("Already use Homebrew? `brew install yt-dlp` works too — NotchFish finds it.")
                        .font(Theme.label(11, .regular))
                        .foregroundStyle(Theme.tertiary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.white.opacity(0.04)))
    }

    private func fact(_ symbol: String, _ text: String) -> some View {
        Label {
            Text(text).font(Theme.label(11.5, .regular)).foregroundStyle(Theme.secondary)
        } icon: {
            Image(systemName: symbol).font(.system(size: 11)).foregroundStyle(Theme.tertiary)
        }
    }
}

/// Storage summary for downloaded YouTube songs: size, limit, clear, and the helper itself.
struct DownloadsBar: View {
    var compact = false
    @ObservedObject private var music = MusicPlayer.shared
    private let limits = [500, 1000, 2000, 5000, 10000]

    var body: some View {
        if compact {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: "internaldrive").font(.system(size: 11)).foregroundStyle(Theme.tertiary)
                    Text("\(music.downloads.count) downloaded · \(mb(music.downloadedBytes))")
                        .font(Theme.label(11, .medium)).foregroundStyle(Theme.secondary)
                    Spacer()
                    moreMenu
                }
                HStack(spacing: 4) {
                    Text("Keep up to").font(Theme.label(11, .regular)).foregroundStyle(Theme.tertiary)
                    limitPicker
                }
            }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.04)))
        } else {
            wide
        }
    }

    private var limitPicker: some View {
        Picker("", selection: $music.cacheLimitMB) {
            ForEach(limits, id: \.self) { Text(mb(Int64($0) * 1_000_000)).tag($0) }
        }
        .pickerStyle(.menu)
        .labelsHidden()
        .fixedSize()
        .controlSize(.small)
        .help("When full, the songs you played longest ago are removed.")
    }

    private var moreMenu: some View {
        Menu {
            Button("Show Downloads in Finder") {
                try? FileManager.default.createDirectory(at: YTDLP.cacheDir, withIntermediateDirectories: true)
                NSWorkspace.shared.open(YTDLP.cacheDir)
            }
            Button("Delete All Downloads", role: .destructive) { music.clearDownloads() }
                .disabled(music.downloads.isEmpty)
            Divider()
            if music.helperSource == "NotchFish" {
                Button("Remove yt-dlp Helper", role: .destructive) { music.removeYTDLP() }
            } else {
                Text("Using yt-dlp from Homebrew")
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    private var wide: some View {
        HStack(spacing: 10) {
            Image(systemName: "internaldrive").font(.system(size: 11)).foregroundStyle(Theme.tertiary)
            Text("Downloaded \(music.downloads.count) song\(music.downloads.count == 1 ? "" : "s") · \(mb(music.downloadedBytes))")
                .font(Theme.label(11.5, .medium))
                .foregroundStyle(Theme.secondary)
            Text("of").font(Theme.label(11.5, .regular)).foregroundStyle(Theme.tertiary)
            Picker("", selection: $music.cacheLimitMB) {
                ForEach(limits, id: \.self) { Text(mb(Int64($0) * 1_000_000)).tag($0) }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .fixedSize()
            .controlSize(.small)
            .help("When full, the songs you played longest ago are removed.")
            Spacer()
            Menu {
                Button("Show Downloads in Finder") {
                    try? FileManager.default.createDirectory(at: YTDLP.cacheDir, withIntermediateDirectories: true)
                    NSWorkspace.shared.open(YTDLP.cacheDir)
                }
                Button("Delete All Downloads", role: .destructive) { music.clearDownloads() }
                    .disabled(music.downloads.isEmpty)
                Divider()
                if music.helperSource == "NotchFish" {
                    Button("Remove yt-dlp Helper", role: .destructive) { music.removeYTDLP() }
                } else {
                    Text("Using yt-dlp from Homebrew")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.04)))
    }

    private func mb(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
