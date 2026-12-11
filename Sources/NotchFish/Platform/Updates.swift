import AppKit
import Sparkle

/// Auto-updates through Sparkle: the appcast published with each GitHub release
/// (SUFeedURL in Info.plist), archives verified with the EdDSA key in SUPublicEDKey.
///
/// NotchFish lives in the notch, so a scheduled check that finds an update does not pop a
/// window over the user's work: Sparkle's "gentle reminders" put it in the status menu, and
/// choosing it opens Sparkle's window.
final class Updates: NSObject, SPUStandardUserDriverDelegate {
    static let shared = Updates()

    /// The version a background check found, e.g. "0.3.0", until the user handles it.
    private(set) var available: String?
    private var controller: SPUStandardUpdaterController?

    /// False in debug builds and builds without an update key (e.g. local `./build.sh debug`).
    var isEnabled: Bool { controller != nil }

    func start() {
        #if DEBUG
        return
        #else
        let key = Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String ?? ""
        let feed = Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") as? String ?? ""
        guard !key.isEmpty, !feed.isEmpty else { return }
        let c = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: nil, userDriverDelegate: self)
        do {
            try c.updater.start()
            controller = c
        } catch {
            ExitLog.write("updates: \(error)")
        }
        #endif
    }

    func checkForUpdates() {
        available = nil
        controller?.checkForUpdates(nil)
    }

    var automaticallyChecks: Bool {
        get { controller?.updater.automaticallyChecksForUpdates ?? false }
        set { controller?.updater.automaticallyChecksForUpdates = newValue }
    }

    var lastChecked: Date? { controller?.updater.lastUpdateCheckDate }

    // MARK: SPUStandardUserDriverDelegate — gentle reminders for a menu-bar app

    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool) -> Bool {
        // Only interrupt if the user is already looking at NotchFish.
        immediateFocus
    }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        if !handleShowingUpdate { available = update.displayVersionString }
        if state.userInitiated || handleShowingUpdate { NSApp.activate(ignoringOtherApps: true) }
    }

    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) { available = nil }
    func standardUserDriverWillFinishUpdateSession() { available = nil }
}
