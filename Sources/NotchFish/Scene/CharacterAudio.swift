import Foundation

// CONTRACT (owned by the AUDIO+UI agent; Notch + Scene call it). Keep signatures.

enum CharacterMoment {
    case bigCatch      // Big Catch celebration (signature SFX + voice line)
    case fidget        // occasional idle action on the strip (quiet; rate-limited)
    case equip         // skin equipped in Wardrobe
    case luckyClaim    // user clicked a Lucky Bite
}

final class CharacterAudio {
    static let shared = CharacterAudio()
    /// Play the skin's sound for a moment (signature SFX and/or a random voice line). Respects sound settings.
    func play(_ moment: CharacterMoment, skin: String) {}
    /// World-event sounds: on start (tapped == nil) and on end (tapped true/false).
    func playEvent(_ e: WorldEvent, tapped: Bool?) {}
}
