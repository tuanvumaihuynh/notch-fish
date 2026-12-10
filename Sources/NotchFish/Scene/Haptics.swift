import AppKit
import SpriteKit

enum Haptics {
    /// Trackpad haptic (only felt while a finger is on the Force Touch trackpad).
    static func tap(_ pattern: NSHapticFeedbackManager.FeedbackPattern = .generic) {
        guard AppSettings.shared.hapticsOn else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
    }
}

/// SKView that accepts the first click even though the panel is non-activating,
/// so a single click on the strip reels immediately. Platform should host FishScene in this.
final class FishSKView: SKView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
