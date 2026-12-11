import AppKit
import SwiftUI

/// Separate "YouTube Library" window: add links, browse playlists, pick songs, manage downloads.
final class YouTubeLibraryController: NSObject, NSWindowDelegate {
    static let shared = YouTubeLibraryController()
    private var window: NSWindow?

    var isVisible: Bool { window?.isVisible ?? false }

    func show() {
        if window == nil { build() }
        if NSApp.activationPolicy() != .regular { NSApp.setActivationPolicy(.regular) }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    private func build() {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 860, height: 600),
                         styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                         backing: .buffered, defer: false)
        w.title = "YouTube Library"
        w.titlebarAppearsTransparent = true
        w.isReleasedWhenClosed = false
        w.minSize = NSSize(width: 720, height: 460)
        w.appearance = NSAppearance(named: .darkAqua)
        w.backgroundColor = NSColor(srgbRed: 0.03, green: 0.07, blue: 0.10, alpha: 1)
        let host = NSHostingController(rootView: YouTubeLibraryView())
        host.sizingOptions = []
        w.contentViewController = host
        w.setContentSize(NSSize(width: 860, height: 600))
        w.center()
        w.setFrameAutosaveName("NotchFishYouTubeLibrary")
        w.delegate = self
        window = w
    }

    func windowWillClose(_ notification: Notification) {
        // Tear the view down (a long list shouldn't keep observing the player while hidden).
        DispatchQueue.main.async { [weak self] in
            self?.window?.contentViewController = nil
            self?.window = nil
            if !MainWindowController.shared.isVisible { NSApp.setActivationPolicy(.accessory) }
        }
    }
}

struct YouTubeLibraryView: View {
    @ObservedObject private var music = MusicPlayer.shared
    @State private var scope: MusicPlayer.Scope = .all
    @State private var search = ""
    @State private var link = ""

    var body: some View {
        Group {
            if music.ytdlpInstalled {
                HStack(spacing: 0) {
                    sidebar.frame(width: 220)
                    Divider().opacity(0.4)
                    main
                }
            } else {
                ScrollView { HelperCard().padding(28).frame(maxWidth: 640) }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Color(hex: 0x060F17))
        .tint(Theme.accent)
        .preferredColorScheme(.dark)
        .onAppear { scope = music.ytScope }
    }

    // MARK: Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 2) {
            Color.clear.frame(height: 30)   // under the transparent title bar
            section("LIBRARY")
            item(.all, "All Songs", "music.note.list")
            item(.downloaded, "Downloaded", "arrow.down.circle")
            if music.links.contains(where: { $0.group == nil }) {
                item(.singles, "Singles", "music.note")
            }
            if !music.groups.isEmpty {
                section("PLAYLISTS").padding(.top, 12)
                ScrollView {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(music.groups, id: \.self) { g in
                            item(.playlist(g), g, "rectangle.stack")
                        }
                    }
                }
            }
            Spacer(minLength: 8)
            AccountRow()
            DownloadsBar(compact: true)
        }
        .padding(10)
        .background(Color.white.opacity(0.02))
    }

    private func section(_ t: String) -> some View {
        Text(t)
            .font(.system(size: 10, weight: .heavy, design: .rounded))
            .tracking(1.1)
            .foregroundStyle(Theme.tertiary)
            .padding(.horizontal, 8)
            .padding(.bottom, 4)
    }

    private func item(_ s: MusicPlayer.Scope, _ title: String, _ symbol: String) -> some View {
        let selected = scope == s
        let count = music.tracks(in: s).count
        let playingHere = music.ytScope == s && music.nowPlaying != nil && AppSettings.shared.ambienceStyle == .youtube
        return Button { scope = s } label: {
            HStack(spacing: 8) {
                Image(systemName: symbol).frame(width: 16)
                Text(title).lineLimit(1)
                Spacer()
                if playingHere { Image(systemName: "speaker.wave.2.fill").font(.system(size: 10)).foregroundStyle(Theme.accent) }
                Text("\(count)").monospacedDigit().foregroundStyle(Theme.tertiary)
            }
            .font(Theme.label(12.5, selected ? .semibold : .regular))
            .foregroundStyle(selected ? .white : Theme.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 7).fill(selected ? Theme.accent.opacity(0.16) : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Main

    private var title: String {
        switch scope {
        case .all: return "All Songs"
        case .downloaded: return "Downloaded"
        case .singles: return "Singles"
        case .playlist(let g): return g
        }
    }

    private var shown: [Track] {
        let all = music.tracks(in: scope)
        let q = search.trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? all : all.filter { $0.title.localizedCaseInsensitiveContains(q) }
    }

    private var main: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                TextField("Paste a YouTube / YT Music link — a video or a whole playlist", text: $link)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(add)
                Button("Add", action: add)
                    .disabled(link.trimmingCharacters(in: .whitespaces).isEmpty || music.busy)
                if music.busy { ProgressView().controlSize(.small) }
            }
            if let s = music.status {
                Text(s).font(Theme.label(11.5, .medium)).foregroundStyle(Color(hex: 0xFFB86B)).lineLimit(2)
            }

            HStack(alignment: .firstTextBaseline, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(Theme.title(22)).foregroundStyle(.white).lineLimit(1)
                    let all = music.tracks(in: scope)
                    let dl = all.filter { music.isDownloaded($0) }.count
                    Text("\(all.count) songs · \(dl) downloaded")
                        .font(Theme.label(11.5, .regular)).foregroundStyle(Theme.tertiary)
                }
                Spacer()
                Button {
                    if let first = music.tracks(in: scope).first { music.play(first, scope: scope) }
                } label: { Label("Play", systemImage: "play.fill") }
                    .buttonStyle(.borderedProminent)
                    .disabled(music.tracks(in: scope).isEmpty)
                if scope != .downloaded {
                    Button {
                        music.downloadAll(in: scope)
                    } label: { Label("Download All", systemImage: "arrow.down.circle") }
                        .disabled(music.tracks(in: scope).allSatisfy { music.isDownloaded($0) })
                }
                Menu {
                    if music.pendingDownloads > 0 {
                        Button("Cancel \(music.pendingDownloads) Queued Downloads") { music.cancelDownloads() }
                    }
                    Button("Delete Downloads Here") {
                        music.tracks(in: scope).forEach { music.deleteDownload($0) }
                    }
                    if scope != .downloaded {
                        Divider()
                        Button(scope == .all ? "Remove All Songs" : "Remove \(title)", role: .destructive) {
                            music.removeTracks(in: scope)
                            scope = .all
                        }
                    }
                } label: { Image(systemName: "ellipsis.circle") }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
            }

            TextField("Search \(title)", text: $search)
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 280)

            if shown.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "music.note.list").font(.system(size: 28)).foregroundStyle(Theme.tertiary)
                    Text(music.links.isEmpty ? "Paste a link above to start your library." : "Nothing here.")
                        .font(Theme.label(12.5)).foregroundStyle(Theme.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(Array(shown.enumerated()), id: \.element.id) { i, t in
                        TrackRow(index: i + 1, track: t, current: music.nowPlaying == t,
                                 play: { music.play(t, scope: scope) }, remove: { music.remove(t) })
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                            .contextMenu { TrackMenu(track: t, play: { music.play(t, scope: scope) }) }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 36)
        .padding(.bottom, 14)
    }

    private func add() {
        music.addLink(link)
        link = ""
    }
}

/// Right-click menu for a song (shared by the Music page and the library window).
struct TrackMenu: View {
    let track: Track
    let play: () -> Void
    @ObservedObject private var music = MusicPlayer.shared

    var body: some View {
        Button("Play", action: play)
        if !track.isFile {
            if music.isDownloaded(track) {
                Button("Delete Download") { music.deleteDownload(track) }
            } else if !music.isDownloading(track) {
                Button("Download") { music.download(track) }
            }
            Button("Open on YouTube") {
                if let u = URL(string: track.source) { NSWorkspace.shared.open(u) }
            }
        } else {
            Button("Show in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: track.source)])
            }
        }
        Divider()
        Button("Remove from List", role: .destructive) { music.remove(track) }
    }
}

/// Opt-in: let yt-dlp use the YouTube login from a browser, so Mixes match yours and private playlists load.
struct AccountRow: View {
    @ObservedObject private var music = MusicPlayer.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: "person.crop.circle").font(.system(size: 11)).foregroundStyle(Theme.tertiary)
                Text("YouTube login from").font(Theme.label(11, .regular)).foregroundStyle(Theme.tertiary)
                Picker("", selection: $music.ytBrowser) {
                    ForEach(YTDLP.browsers, id: \.id) { Text($0.name).tag($0.id) }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .fixedSize()
                .controlSize(.small)
            }
            Text(music.ytBrowser.isEmpty
                 ? "Off: Mixes are YouTube's generic version, not your personal one."
                 : "Used only to read playlists and Mixes, never to download songs. yt-dlp warns heavy use of an account can get it banned; a spare account is safer. macOS may ask for Keychain access.")
                .font(Theme.label(10, .regular))
                .foregroundStyle(Theme.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.04)))
        .help("Mixes (playlists YouTube makes for you) differ per account. With a login, the Mix you add matches yours more closely and private playlists work.")
    }
}
