import AppKit

/// Loads bundled game assets (Sources/NotchFish/Resources → NotchFish.app/Contents/Resources/Game).
/// When running from `swift run`/.build (no .app), falls back to the source tree.
enum Assets {
    static let root: URL? = {
        if let r = Bundle.main.resourceURL?.appendingPathComponent("Game"),
           FileManager.default.fileExists(atPath: r.path) { return r }
        // Dev fallback: walk up from the executable to find Sources/NotchFish/Resources.
        var dir = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath().deletingLastPathComponent()
        for _ in 0..<8 {
            let c = dir.appendingPathComponent("Sources/NotchFish/Resources")
            if FileManager.default.fileExists(atPath: c.path) { return c }
            dir = dir.deletingLastPathComponent()
        }
        return nil
    }()

    private static var imageCache: [String: NSImage] = [:]

    /// AI-art sprite frame for a skin (64×64 px, transparent, bottom-anchored), e.g. "idle", "idle_b", "pull", "fidget".
    /// nil when the skin has no imported art yet (callers fall back to SkinArt pixel grids).
    static func skinFrame(_ skinID: String, _ frame: String) -> NSImage? {
        image("Skins/\(skinID)/\(frame).png")
    }

    /// Large celebration art for the Big Catch moment (256×256), nil if missing.
    static func splash(_ skinID: String) -> NSImage? { image("Skins/\(skinID)/splash.png") }

    static func hasArt(_ skinID: String) -> Bool { skinFrame(skinID, "idle") != nil }

    static func image(_ relative: String) -> NSImage? {
        if let c = imageCache[relative] { return c }
        guard let url = root?.appendingPathComponent(relative),
              let img = NSImage(contentsOf: url) else { return nil }
        imageCache[relative] = img
        return img
    }

    /// Audio files under Audio/<folder>/ whose name starts with `prefix` (mp3/m4a/wav/caf), sorted.
    /// Voice lines dropped in later (e.g. Audio/voice/fan_doraemon_*.mp3) are picked up automatically.
    static func audio(_ folder: String, prefix: String) -> [URL] {
        guard let dir = root?.appendingPathComponent("Audio/\(folder)"),
              let items = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { return [] }
        let exts: Set<String> = ["mp3", "m4a", "wav", "caf", "aiff"]
        return items.filter { $0.lastPathComponent.hasPrefix(prefix) && exts.contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }
}
