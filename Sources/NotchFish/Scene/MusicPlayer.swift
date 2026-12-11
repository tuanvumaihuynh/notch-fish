import AVFoundation
import AppKit
import Combine

/// One song in a playlist: a file on this Mac or a YouTube / YT Music link.
struct Track: Codable, Identifiable, Hashable {
    var id = UUID()
    var title: String
    /// File path (My Music) or web URL (YouTube).
    var source: String
    /// YouTube playlist this song came from (nil = added as a single video).
    var group: String? = nil
    var isFile: Bool { !source.hasPrefix("http") }
}

/// Plays the user's own music ("My Music" files, YouTube links) with AVPlayer.
/// Ambience decides *whether* it plays; this owns the queues, yt-dlp, and "now playing" state.
final class MusicPlayer: ObservableObject {
    static let shared = MusicPlayer()

    @Published private(set) var files: [Track] = []
    @Published private(set) var links: [Track] = []
    @Published private(set) var nowPlaying: Track?
    /// Shown under the YouTube card while resolving / when something fails.
    @Published private(set) var status: String?
    @Published private(set) var busy = false
    /// Another app (Spotify, Apple Music) is playing; our music yields to it.
    @Published private(set) var otherAppPlaying = false
    @Published var ytdlpInstalled = false
    /// 0...1 while the yt-dlp helper is downloading.
    @Published private(set) var installProgress: Double?
    /// Downloaded YouTube audio: file key (video ID) → bytes on disk.
    @Published private(set) var downloads: [String: Int64] = [:]
    /// Keys being downloaded right now (playing, prefetch, or "Download" from the menu).
    @Published private(set) var downloading: Set<String> = []
    /// Max size of the download cache, in MB (oldest-played songs are removed past this).
    /// Browser whose YouTube login yt-dlp uses ("" = none). Off by default.
    @Published var ytBrowser: String = "" { didSet { d.set(ytBrowser, forKey: "music.ytBrowser") } }
    @Published var cacheLimitMB: Int = 1000 {
        didSet { d.set(cacheLimitMB, forKey: "music.cacheLimitMB"); YTDLP.trimCache(); refreshDownloads() }
    }
    private var installObservation: NSKeyValueObservation?

    private var player: AVPlayer?
    private var endObserver: Any?
    private var active: AmbienceStyle?
    private var index: [AmbienceStyle: Int] = [:]
    private var resolveTask: Process?
    private let d = UserDefaults.standard
    private var cancellables: Set<AnyCancellable> = []

    private init() {
        files = load("music.files")
        links = load("music.links")
        d.register(defaults: ["music.cacheLimitMB": 1000])
        cacheLimitMB = d.integer(forKey: "music.cacheLimitMB")
        ytBrowser = d.string(forKey: "music.ytBrowser") ?? ""
        ytdlpInstalled = YTDLP.binary() != nil
        refreshDownloads()
        loadResume()
        AppSettings.shared.$ambienceVolume.sink { [weak self] v in
            self?.player?.volume = AudioHub.gain(v, curve: 1.3)
        }.store(in: &cancellables)
        watchOtherPlayers()
    }

    /// What the YouTube source plays: everything, one playlist, singles, or only downloaded songs.
    enum Scope: Hashable { case all, downloaded, singles, playlist(String) }
    @Published private(set) var ytScope: Scope = .all

    func queue(_ style: AmbienceStyle) -> [Track] { style == .mine ? files : tracks(in: ytScope) }

    func tracks(in scope: Scope) -> [Track] {
        switch scope {
        case .all: return links
        case .downloaded: return links.filter { isDownloaded($0) }
        case .singles: return links.filter { $0.group == nil }
        case .playlist(let g): return links.filter { $0.group == g }
        }
    }

    /// Playlist names in the order they were added.
    var groups: [String] {
        var seen = Set<String>(), out: [String] = []
        for t in links { if let g = t.group, seen.insert(g).inserted { out.append(g) } }
        return out
    }

    /// Seconds into the current song (drives the strip's beat visuals).
    var position: Double { player.map { CMTimeGetSeconds($0.currentTime()) }.flatMap { $0.isFinite ? $0 : nil } ?? 0 }
    var isPlaying: Bool { (player?.rate ?? 0) > 0 }

    // MARK: Transport (called by Ambience)

    func play(_ style: AmbienceStyle) {
        guard style.isPlaylist else { return }
        if active == style, let p = player {
            if p.rate == 0 { p.play() }
            return
        }
        active = style
        startCurrent()
    }

    func pause() {
        player?.pause()
        saveResume()
    }

    /// Stop and forget the current item (style switched away).
    func stop() {
        saveResume()
        active = nil
        resolveTask?.terminate(); resolveTask = nil
        teardown()
        nowPlaying = nil
    }

    func next() { advance(+1) }
    func previous() { advance(-1) }

    /// Play a YouTube song with `scope` as the queue (next/previous stay inside it).
    func play(_ track: Track, scope: Scope) {
        ytScope = scope
        play(track, in: .youtube)
    }

    /// Jump to a specific track in a queue and play it.
    func play(_ track: Track, in style: AmbienceStyle) {
        if style == .youtube, !tracks(in: ytScope).contains(track) { ytScope = .all }
        guard let i = queue(style).firstIndex(of: track) else { return }
        index[style] = i
        active = nil
        if AppSettings.shared.ambienceStyle != style || !MusicControl.isOn {
            MusicControl.select(style)   // Ambience will call play(style)
        } else {
            play(style)
        }
    }

    private func advance(_ step: Int) {
        guard let st = active else { return }
        let q = queue(st)
        guard !q.isEmpty else { return }
        index[st] = ((index[st] ?? 0) + step + q.count) % q.count
        startCurrent()
    }

    private func startCurrent() {
        guard let st = active else { return }
        let q = queue(st)
        teardown()
        guard !q.isEmpty else {
            nowPlaying = nil
            status = st == .mine ? "Add songs to start." : "Paste a link to start."
            return
        }
        // First play this session: continue the song we left off on.
        if index[st] == nil, let r = resume[st], let j = q.firstIndex(where: { $0.id == r.trackID }) {
            index[st] = j
            pendingSeek = (r.trackID, r.position)
        }
        let i = min(index[st] ?? 0, q.count - 1)
        index[st] = i
        let t = q[i]
        if pendingSeek?.id != t.id { pendingSeek = nil }
        nowPlaying = t
        status = nil
        if t.isFile {
            start(URL(fileURLWithPath: t.source))
        } else {
            if let f = YTDLP.cachedFile(t.source) {
                start(f)
                prefetchNext()
                return
            }
            // A prefetch may be fetching this very song: stop it (yt-dlp resumes its .part file).
            prefetchTask?.terminate(); prefetchTask = nil
            busy = true
            status = "Loading…"
            fetch(t.source) { [weak self] result in
                guard let self, self.active == st, self.nowPlaying == t else { return }
                self.busy = false
                switch result {
                case .success(let f):
                    self.status = nil
                    self.start(f)
                    self.prefetchNext()
                case .failure(let e):
                    self.status = e.localizedDescription
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                        guard let self, self.nowPlaying == t else { return }
                        self.advance(+1)
                    }
                }
            }
        }
    }

    /// Download the next YouTube track in the background so the change of song is instant.
    private func prefetchNext() {
        guard let st = active, st == .youtube else { return }
        let q = queue(st)
        guard q.count > 1 else { return }
        let n = q[((index[st] ?? 0) + 1) % q.count]
        guard YTDLP.cachedFile(n.source) == nil, prefetchTask == nil else { return }
        prefetchTask = downloadTracked(n.source) { [weak self] _ in self?.prefetchTask = nil }
    }
    private var prefetchTask: Process?

    private func start(_ url: URL) {
        let item = AVPlayerItem(url: url)
        // Small forward buffer: streaming audio, not video.
        item.preferredForwardBufferDuration = 20
        let p = AVPlayer(playerItem: item)
        p.automaticallyWaitsToMinimizeStalling = true
        p.volume = AudioHub.gain(AppSettings.shared.ambienceVolume, curve: 1.3)
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item,
                                                             queue: .main) { [weak self] _ in self?.advance(+1) }
        item.publisher(for: \.status).receive(on: DispatchQueue.main).sink { [weak self] s in
            guard let self, s == .failed else { return }
            self.status = "Can't play this one — skipping."
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                guard let self, self.player === p else { return }
                self.advance(+1)
            }
        }.store(in: &itemCancellables)
        if let s = pendingSeek, s.id == nowPlaying?.id, s.position > 3 {
            p.seek(to: CMTime(seconds: s.position, preferredTimescale: 600))
        }
        pendingSeek = nil
        timeObserver = p.addPeriodicTimeObserver(forInterval: CMTime(seconds: 5, preferredTimescale: 1), queue: .main) {
            [weak self] _ in self?.saveResume()
        }
        timeOwner = p
        player = p
        p.play()
    }
    private var timeObserver: Any?
    private weak var timeOwner: AVPlayer?

    // MARK: Resume where we left off

    private struct Resume: Codable { var trackID: UUID; var position: Double; var scope: String? }
    private var resume: [AmbienceStyle: Resume] = [:]
    private var pendingSeek: (id: UUID, position: Double)?

    /// Remember the current song + position (per source) so the next launch continues from there.
    func saveResume() {
        guard let st = active, let t = nowPlaying, let p = player else { return }
        let pos = CMTimeGetSeconds(p.currentTime())
        resume[st] = Resume(trackID: t.id, position: pos.isFinite ? pos : 0,
                            scope: st == .youtube ? Self.encode(ytScope) : nil)
        var raw: [String: Resume] = [:]
        for (k, v) in resume { raw[k.rawValue] = v }
        d.set(try? JSONEncoder().encode(raw), forKey: "music.resume")
    }

    private func loadResume() {
        guard let data = d.data(forKey: "music.resume"),
              let raw = try? JSONDecoder().decode([String: Resume].self, from: data) else { return }
        for (k, v) in raw { if let st = AmbienceStyle(rawValue: k) { resume[st] = v } }
        if let s = resume[.youtube]?.scope { ytScope = Self.decode(s) }
    }

    private static func encode(_ s: Scope) -> String {
        switch s {
        case .all: return "all"
        case .downloaded: return "downloaded"
        case .singles: return "singles"
        case .playlist(let g): return "pl:" + g
        }
    }
    private static func decode(_ s: String) -> Scope {
        switch s {
        case "downloaded": return .downloaded
        case "singles": return .singles
        default: return s.hasPrefix("pl:") ? .playlist(String(s.dropFirst(3))) : .all
        }
    }
    private var itemCancellables: Set<AnyCancellable> = []

    private func teardown() {
        if let o = timeObserver { timeOwner?.removeTimeObserver(o); timeObserver = nil }
        player?.pause()
        player?.replaceCurrentItem(with: nil)
        player = nil
        itemCancellables.removeAll()
        if let o = endObserver { NotificationCenter.default.removeObserver(o); endObserver = nil }
    }

    // MARK: Library

    func addFiles(_ urls: [URL]) {
        let exts: Set<String> = ["mp3", "m4a", "aac", "wav", "aiff", "aif", "flac", "caf", "alac", "mp4"]
        var found: [URL] = []
        for u in urls {
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: u.path, isDirectory: &isDir), isDir.boolValue {
                let e = FileManager.default.enumerator(at: u, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
                while found.count < 2000, let f = e?.nextObject() as? URL {
                    if exts.contains(f.pathExtension.lowercased()) { found.append(f) }
                }
            } else if exts.contains(u.pathExtension.lowercased()) {
                found.append(u)
            }
        }
        let known = Set(files.map(\.source))
        let new = found.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
            .filter { !known.contains($0.path) }
            .map { Track(title: $0.deletingPathExtension().lastPathComponent, source: $0.path) }
        files += new
        save()
    }

    /// Add one or more YouTube / YT Music links (a playlist link expands to its videos).
    func addLink(_ raw: String) {
        guard let s = YTDLP.normalize(raw) else {
            status = "That doesn't look like a YouTube link."
            return
        }
        guard YTDLP.binary() != nil else { status = "Install the YouTube helper first."; return }
        busy = true
        status = "Reading link…"
        YTDLP.list(s) { [weak self] result in
            guard let self else { return }
            self.busy = false
            switch result {
            case .success(let items):
                let known = Set(self.links.map(\.source))
                let new = items.filter { !known.contains($0.source) }
                self.links += new
                self.save()
                self.status = new.isEmpty ? "Already in your list." : nil
                if AppSettings.shared.ambienceStyle == .youtube, self.nowPlaying == nil, MusicControl.isOn {
                    self.active = nil
                    self.play(.youtube)
                }
            case .failure(let e):
                self.status = e.localizedDescription
            }
        }
    }

    func remove(_ track: Track) {
        let wasPlaying = nowPlaying == track
        files.removeAll { $0 == track }
        links.removeAll { $0 == track }
        save()
        if wasPlaying, let st = active { index[st] = max(0, (index[st] ?? 0)); startCurrent() }
    }

    /// Remove every song of one playlist (or the singles) from the list.
    func removeTracks(in scope: Scope) {
        let gone = Set(tracks(in: scope).map(\.id))
        let wasPlaying = nowPlaying.map { gone.contains($0.id) } ?? false
        links.removeAll { gone.contains($0.id) }
        if case .playlist = ytScope { ytScope = .all }
        save()
        if wasPlaying, active == .youtube { startCurrent() }
    }

    /// Download every song in a scope, two at a time.
    func downloadAll(in scope: Scope) {
        let want = tracks(in: scope).filter { !isDownloaded($0) && !isDownloading($0) }
        let queued = Set(downloadQueue.map(\.id))
        downloadQueue += want.filter { !queued.contains($0.id) }
        pumpDownloads()
    }

    func cancelDownloads() { downloadQueue.removeAll() }
    var pendingDownloads: Int { downloadQueue.count }

    private var downloadQueue: [Track] = []
    private var queueRunning = 0
    private func pumpDownloads() {
        while queueRunning < 2, !downloadQueue.isEmpty {
            let t = downloadQueue.removeFirst()
            guard !isDownloaded(t), !isDownloading(t) else { continue }
            queueRunning += 1
            downloadTracked(t.source) { [weak self] _ in
                guard let self else { return }
                self.queueRunning -= 1
                self.pumpDownloads()
            }
        }
        objectWillChange.send()
    }

    func clear(_ style: AmbienceStyle) {
        if style == .mine { files = [] } else { links = [] }
        save()
        if active == style { stop(); active = style; startCurrent() }
    }

    private func rename(_ t: Track, to title: String) {
        if let i = links.firstIndex(of: t) { links[i].title = title; nowPlaying = links[i]; save() }
    }

    private func load(_ key: String) -> [Track] {
        guard let data = d.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([Track].self, from: data)) ?? []
    }

    private func save() {
        d.set(try? JSONEncoder().encode(files), forKey: "music.files")
        d.set(try? JSONEncoder().encode(links), forKey: "music.links")
    }

    // MARK: yt-dlp

    /// Where the helper comes from, for the UI ("NotchFish" = our own copy, "Homebrew" = system install).
    var helperSource: String? {
        guard let b = YTDLP.binary() else { return nil }
        return b == YTDLP.ownCopy.path ? "NotchFish" : "Homebrew"
    }

    func installYTDLP() {
        installProgress = 0
        status = nil
        installObservation = YTDLP.install(progress: { [weak self] f in
            self?.installProgress = f
        }) { [weak self] ok in
            guard let self else { return }
            self.installProgress = nil
            self.installObservation = nil
            self.ytdlpInstalled = ok
            self.status = ok ? nil : "Download failed. You can also install it with: brew install yt-dlp"
        }
    }

    /// Delete our own copy of yt-dlp (a Homebrew install is left alone).
    func removeYTDLP() {
        try? FileManager.default.removeItem(at: YTDLP.ownCopy)
        ytdlpInstalled = YTDLP.binary() != nil
    }

    // MARK: Downloads

    func isDownloaded(_ t: Track) -> Bool { !t.isFile && downloads[YTDLP.key(t.source)] != nil }
    func isDownloading(_ t: Track) -> Bool { !t.isFile && downloading.contains(YTDLP.key(t.source)) }
    var downloadedBytes: Int64 { downloads.values.reduce(0, +) }

    /// Save a song for offline / instant play.
    func download(_ t: Track) {
        guard !t.isFile, !isDownloaded(t), !isDownloading(t) else { return }
        downloadTracked(t.source) { [weak self] r in
            if case .failure(let e) = r { self?.status = e.localizedDescription }
        }
    }

    func deleteDownload(_ t: Track) {
        guard let f = YTDLP.cachedFile(t.source, touch: false) else { return }
        try? FileManager.default.removeItem(at: f)
        refreshDownloads()
    }

    func clearDownloads() {
        try? FileManager.default.removeItem(at: YTDLP.cacheDir)
        refreshDownloads()
    }

    func refreshDownloads() {
        let keys: [URLResourceKey] = [.fileSizeKey]
        let files = (try? FileManager.default.contentsOfDirectory(at: YTDLP.cacheDir, includingPropertiesForKeys: keys)) ?? []
        var map: [String: Int64] = [:]
        for f in files where f.pathExtension != "part" && f.pathExtension != "ytdl" {
            map[f.deletingPathExtension().lastPathComponent] = Int64((try? f.resourceValues(forKeys: Set(keys)).fileSize) ?? 0)
        }
        downloads = map
    }

    @discardableResult
    private func downloadTracked(_ link: String, _ done: @escaping (Result<URL, Error>) -> Void) -> Process? {
        let k = YTDLP.key(link)
        downloading.insert(k)
        return YTDLP.download(link) { [weak self] r in
            self?.downloading.remove(k)
            self?.refreshDownloads()
            done(r)
        }
    }

    private func fetch(_ link: String, _ done: @escaping (Result<URL, Error>) -> Void) {
        resolveTask?.terminate()
        resolveTask = downloadTracked(link) { [weak self] r in
            self?.resolveTask = nil
            done(r)
        }
    }

    // MARK: Spotify / Apple Music

    /// Pause our music while Spotify or Apple Music plays; resume when they stop.
    private func watchOtherPlayers() {
        let dnc = DistributedNotificationCenter.default()
        for name in ["com.spotify.client.PlaybackStateChanged", "com.apple.Music.playerInfo", "com.apple.iTunes.playerInfo"] {
            dnc.addObserver(forName: Notification.Name(name), object: nil, queue: .main) { [weak self] n in
                let state = n.userInfo?["Player State"] as? String
                self?.setOtherPlaying(state == "Playing")
            }
        }
    }

    private func setOtherPlaying(_ v: Bool) {
        guard otherAppPlaying != v else { return }
        otherAppPlaying = v
        Ambience.shared.refresh()
    }
}

private final class Locked<T>: @unchecked Sendable {
    private let lock = NSLock()
    private var v: T
    init(_ v: T) { self.v = v }
    var value: T {
        get { lock.lock(); defer { lock.unlock() }; return v }
        set { lock.lock(); v = newValue; lock.unlock() }
    }
}

/// Thin wrapper around the yt-dlp command line (system install or our own copy in Application Support).
enum YTDLP {
    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    /// Browsers yt-dlp can read a YouTube login from ("" = don't use any login).
    static let browsers: [(id: String, name: String)] = [
        ("", "Off"), ("chrome", "Chrome"), ("safari", "Safari"), ("firefox", "Firefox"),
        ("brave", "Brave"), ("edge", "Edge"), ("vivaldi", "Vivaldi"), ("opera", "Opera"),
    ]

    static var ownCopy: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("NotchFish/bin/yt-dlp")
    }

    static func binary() -> String? {
        let candidates = [ownCopy.path, "/opt/homebrew/bin/yt-dlp", "/usr/local/bin/yt-dlp"]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    /// Download the official standalone macOS build from the yt-dlp GitHub releases.
    static func install(progress: @escaping (Double) -> Void, _ done: @escaping (Bool) -> Void) -> NSKeyValueObservation {
        let src = URL(string: "https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp_macos")!
        let task = URLSession.shared.downloadTask(with: src) { tmp, resp, _ in
            var ok = false
            if let tmp, (resp as? HTTPURLResponse)?.statusCode == 200 {
                let fm = FileManager.default
                try? fm.createDirectory(at: ownCopy.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? fm.removeItem(at: ownCopy)
                if (try? fm.moveItem(at: tmp, to: ownCopy)) != nil {
                    ok = (try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: ownCopy.path)) != nil
                    _ = run(["-d", "com.apple.quarantine", ownCopy.path], exe: "/usr/bin/xattr")
                }
            }
            DispatchQueue.main.async { done(ok) }
        }
        let obs = task.progress.observe(\.fractionCompleted) { p, _ in
            let f = p.fractionCompleted
            DispatchQueue.main.async { progress(f) }
        }
        task.resume()
        return obs
    }

    /// Expand a link into tracks (one video, or every entry of a playlist). Titles only; no stream URLs yet.
    static func list(_ link: String, _ done: @escaping (Result<[Track], Error>) -> Void) {
        let isPlaylist = URLComponents(string: link)?.queryItems?.contains { $0.name == "list" } ?? false
        let isMix = URLComponents(string: link)?.queryItems?.first(where: { $0.name == "list" })?.value?.hasPrefix("RD") ?? false
        var args = ["--flat-playlist", "--no-warnings", "--ignore-errors", "--playlist-end", isMix ? "50" : "2000",
                    "--print", "%(playlist_title|)s\t%(title)s\t%(webpage_url,url)s"]
        if !isPlaylist { args.append("--no-playlist") }
        async(args + [link], useLogin: true) { r in
            let parsed: Result<[Track], Error> = r.flatMap { out in
                let tracks = out.split(separator: "\n").compactMap { line -> Track? in
                    let parts = line.split(separator: "\t", maxSplits: 2, omittingEmptySubsequences: false).map(String.init)
                    guard parts.count == 3, parts[2].hasPrefix("http"), parts[1] != "NA",
                          !parts[1].isEmpty, parts[1] != "[Private video]", parts[1] != "[Deleted video]" else { return nil }
                    let g = parts[0].trimmingCharacters(in: .whitespaces)
                    return Track(title: parts[1], source: parts[2], group: isPlaylist && !g.isEmpty && g != "NA" ? g : nil)
                }
                return tracks.isEmpty ? .failure(Failure(message: "No videos found at that link.")) : .success(tracks)
            }
            // A playlist that can't be read (private, Mix…) still has a playable video: fall back to it.
            if case .failure = parsed, isPlaylist, let single = singleVideo(link) {
                list(single, done)
            } else {
                done(parsed)
            }
        }
    }

    /// Clean a pasted link: YT Music → YouTube, drop tracking params, drop endless Mix/Radio lists.
    static func normalize(_ raw: String) -> String? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var c = URLComponents(string: s), let host = c.host?.lowercased(),
              host.hasSuffix("youtube.com") || host == "youtu.be" else { return nil }
        if host == "youtu.be" {
            let id = String(c.path.dropFirst())
            guard !id.isEmpty else { return nil }
            return "https://www.youtube.com/watch?v=\(id)"
        }
        c.scheme = "https"
        c.host = "www.youtube.com"
        if c.path.hasPrefix("/shorts/") {
            return "https://www.youtube.com/watch?v=\(c.path.dropFirst("/shorts/".count))"
        }
        let items = (c.queryItems ?? []).filter { $0.name == "v" || $0.name == "list" }
        let hasVideo = items.contains { $0.name == "v" }
        // Mixes (list=RD…) only resolve together with a video: keep them as watch?v=…&list=RD…
        if c.path == "/playlist" || !hasVideo, let l = items.first(where: { $0.name == "list" })?.value {
            return "https://www.youtube.com/playlist?list=\(l)"
        }
        guard hasVideo else { return nil }
        c.path = "/watch"
        c.queryItems = items
        return c.string
    }

    private static func singleVideo(_ link: String) -> String? {
        guard let v = URLComponents(string: link)?.queryItems?.first(where: { $0.name == "v" })?.value else { return nil }
        return "https://www.youtube.com/watch?v=\(v)"
    }

    /// Downloaded audio lives here (~/Library/Caches/NotchFish/youtube/<videoID>.<ext>), capped at `cacheLimit`.
    static var cacheDir: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("NotchFish/youtube", isDirectory: true)
    }
    static var cacheLimit: Int64 { Int64(max(100, UserDefaults.standard.integer(forKey: "music.cacheLimitMB"))) * 1_000_000 }

    /// Stable file key for a link: the video ID when we can find it.
    static func key(_ link: String) -> String {
        if let c = URLComponents(string: link) {
            if let v = c.queryItems?.first(where: { $0.name == "v" })?.value, !v.isEmpty { return v }
            if c.host?.contains("youtu.be") == true { return String(c.path.dropFirst()) }
        }
        return String(link.unicodeScalars.reduce(UInt64(1469598103934665603)) { ($0 ^ UInt64($1.value)) &* 1099511628211 }, radix: 16)
    }

    static func cachedFile(_ link: String, touch: Bool = true) -> URL? {
        let k = key(link)
        let files = (try? FileManager.default.contentsOfDirectory(at: cacheDir, includingPropertiesForKeys: nil)) ?? []
        guard let f = files.first(where: { $0.deletingPathExtension().lastPathComponent == k && $0.pathExtension != "part" }) else { return nil }
        if touch { try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: f.path) }   // LRU touch
        return f
    }

    /// Let yt-dlp fetch the audio itself (it handles YouTube's signatures and headers; a raw stream URL
    /// handed to AVPlayer is often refused). m4a/AAC preferred so AVPlayer can play it without ffmpeg.
    @discardableResult
    static func download(_ link: String, _ done: @escaping (Result<URL, Error>) -> Void) -> Process? {
        try? FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
        let k = key(link)
        return async(["-f", "bestaudio[ext=m4a]/bestaudio[acodec^=mp4a]/18", "--no-playlist", "--no-warnings",
                      "--no-progress", "-o", cacheDir.appendingPathComponent("\(k).%(ext)s").path,
                      "--print", "after_move:filepath", link]) { r in
            done(r.flatMap { out in
                let path = out.split(separator: "\n").last.map(String.init) ?? ""
                guard !path.isEmpty, FileManager.default.fileExists(atPath: path) else {
                    return .failure(Failure(message: "Couldn't load this video."))
                }
                trimCache()
                return .success(URL(fileURLWithPath: path))
            })
        }
    }

    /// Delete least-recently-played files until the cache fits under `cacheLimit`.
    static func trimCache() {
        let keys: [URLResourceKey] = [.contentModificationDateKey, .fileSizeKey]
        guard let files = try? FileManager.default.contentsOfDirectory(at: cacheDir, includingPropertiesForKeys: keys) else { return }
        var items = files.compactMap { f -> (URL, Date, Int64)? in
            guard let v = try? f.resourceValues(forKeys: Set(keys)) else { return nil }
            return (f, v.contentModificationDate ?? .distantPast, Int64(v.fileSize ?? 0))
        }
        var total = items.reduce(0) { $0 + $1.2 }
        items.sort { $0.1 < $1.1 }
        for (f, _, size) in items where total > cacheLimit {
            try? FileManager.default.removeItem(at: f)
            total -= size
        }
    }

    @discardableResult
    private static func async(_ args: [String], useLogin: Bool = false,
                              _ done: @escaping (Result<String, Error>) -> Void) -> Process? {
        guard let exe = binary() else { done(.failure(Failure(message: "YouTube helper not installed."))); return nil }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: exe)
        // Opt-in: use the browser's YouTube login (personal Mixes, private / age-gated playlists).
        // Only for reading playlists: song downloads never use the account (yt-dlp warns heavy
        // logged-in downloading can get an account banned).
        let browser = useLogin ? (UserDefaults.standard.string(forKey: "music.ytBrowser") ?? "") : ""
        p.arguments = browser.isEmpty ? args : ["--cookies-from-browser", browser] + args
        let out = Pipe(), err = Pipe()
        p.standardOutput = out
        p.standardError = err
        do { try p.run() } catch { done(.failure(error)); return nil }
        // Drain the pipes while it runs (a long playlist would otherwise fill the pipe and stall yt-dlp).
        let errData = Locked(Data())
        DispatchQueue.global(qos: .utility).async {
            errData.value = err.fileHandleForReading.readDataToEndOfFile()
        }
        DispatchQueue.global(qos: .utility).async {
            let outData = out.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            let proc = p
            let o = String(data: outData, encoding: .utf8) ?? ""
            let e = String(data: errData.value, encoding: .utf8) ?? ""
            DispatchQueue.main.async {
                if proc.terminationReason == .uncaughtSignal { return }   // cancelled
                if proc.terminationStatus == 0 { done(.success(o)) }
                else {
                    let msg = e.split(separator: "\n").last { $0.contains("ERROR") }.map(String.init) ?? "yt-dlp failed."
                    done(.failure(Failure(message: msg.replacingOccurrences(of: "ERROR: ", with: ""))))
                }
            }
        }
        return p
    }

    private static func run(_ args: [String], exe: String) -> Int32 {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: exe)
        p.arguments = args
        try? p.run()
        p.waitUntilExit()
        return p.terminationStatus
    }
}
