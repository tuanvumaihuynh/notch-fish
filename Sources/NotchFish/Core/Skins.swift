import Foundation

/// Fisher skins (cosmetic only). `originals` are original designs; fan-art parodies live in FanSkins.swift (FanPack).
struct Skin: Identifiable, Hashable {
    let id: String
    let name: String
    let tagline: String
    let price: Int
    let tier: Rarity            // drives card glow / sort
    /// Art direction for the pixel artist (Scene/SkinArt.swift).
    let artNotes: String
}

enum Skins {
    static let defaultID = "angler"

    /// Only the free default angler + the Fan Pack (user decision: original troll pack removed).
    static let all: [Skin] = originals.filter { $0.id == defaultID } + (FanPack.enabled ? FanPack.skins : [])

    static let originals: [Skin] = [
        .init(id: "angler", name: "Old Angler", tagline: "Straw hat. Infinite patience.", price: 0, tier: .common,
              artNotes: "The current default fisher: straw hat, red shirt, blue pants, calm."),
        .init(id: "uncle", name: "Shirtless Uncle", tagline: "Beer belly, plastic stool, zero worries.", price: 3_000, tier: .common,
              artNotes: "Vietnamese 'chú' sitting on a tiny red plastic stool, shirtless big round belly, white tank top pushed up, shorts, honeycomb flip-flops, toothpick in mouth, cup of iced tea nearby. Fidgets: scratches belly, sips tea, fans himself."),
        .init(id: "cat", name: "Sleepy Cat", tagline: "Fishing is just napping with extra steps.", price: 8_000, tier: .uncommon,
              artNotes: "Orange chonky cat holding the rod with a paw, eyes half closed. Idle: head droops then snaps awake, 'z' bubbles. Fidgets: licks paw, big yawn, tail flick."),
        .init(id: "skeleton", name: "Still Waiting", tagline: "Waited for a bite since 2009.", price: 15_000, tier: .uncommon,
              artNotes: "Skeleton in a faded fishing vest + cobweb on the hat, spider dangling from the brim. Idle: jaw clacks, skull tilts. Fidgets: checks a broken wristwatch, jaw falls off and is put back."),
        .init(id: "suitfish", name: "Fish in a Suit", tagline: "Turning the tables. Fishing for humans.", price: 25_000, tier: .rare,
              artNotes: "A fish standing upright in a black business suit and red tie, briefcase beside, fishing with a rod; bait is a tiny paper with '$'. Smug face. Fidgets: adjusts tie, checks phone, sips coffee."),
        .init(id: "sandal", name: "Samurai Sandal", tagline: "Brainrot warrior of the honeycomb clan.", price: 40_000, tier: .rare,
              artNotes: "Anthropomorphic Vietnamese honeycomb flip-flop (dép tổ ong, white with holes, blue strap as headband) with tiny arms/legs, katana on back, fishing with the katana. Fidgets: dramatic sword pose, strap flutters in wind."),
        .init(id: "boba", name: "Boba Warrior", tagline: "Fully loaded with tapioca ammo.", price: 60_000, tier: .epic,
              artNotes: "A bubble-tea cup with legs and arms, big straw like a helmet antenna, black pearls visible, angry eyebrows, fishing with the straw. Fidgets: slurps itself, pearls bounce, shoots a pearl."),
        .init(id: "banhmi", name: "Bánh Mì Ninja", tagline: "Crispy outside. Deadly inside.", price: 90_000, tier: .epic,
              artNotes: "A Vietnamese baguette sandwich wearing a ninja headband, cilantro sprouting like hair, chili sticking out, holds rod like a katana. Fidgets: ninja pose, smoke-bomb puff, crumb falls."),
        .init(id: "alien", name: "Nón Lá Alien", tagline: "Came 40 light years for this pond.", price: 150_000, tier: .legendary,
              artNotes: "Green little alien with big black eyes wearing a Vietnamese conical hat (nón lá), sitting in a tiny UFO hovering over the dock, tractor-beam line. Fidgets: UFO lights blink, beams up a fish to inspect, antenna wiggle."),
        .init(id: "chad", name: "Chad Angler", tagline: "Doesn't wait for fish. Fish wait for him.", price: 500_000, tier: .mythic,
              artNotes: "Absurdly buff original 'gigachad'-style fisher (NOT a real person's likeness): huge square jaw, chiseled face in grayscale with dramatic shading, tiny head on massive shoulders, tank top, sunglasses pushed up, fishing with ONE finger holding the rod, other arm flexing. Idle: pecs bounce alternately, slow confident nod. Fidgets: flexes both arms, eyebrow raise, sparkle glint on jaw."),
    ]

    static let byID: [String: Skin] = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
}

/// Live musical timing published by the audio layer (Scene/Ambience) and read by the strip scene.
/// All reads happen on the main thread; the audio layer updates `clock` when playback (re)starts.
final class MusicSync {
    static let shared = MusicSync()

    /// Currently audible style (nil = silent). Fades count as playing.
    var style: AmbienceStyle?
    /// Beats per minute of the current style (lofi ~76; rain/pond use a slow pseudo-pulse).
    var bpm: Double = 76
    /// Closure returning seconds elapsed in the current loop's musical timeline (sample-accurate when possible).
    var position: (() -> Double)?
    /// 0...1 current overall loudness envelope (fades, rain swells), for intensity-driven visuals.
    var energy: Double = 0

    var isPlaying: Bool { style != nil && style != .off }

    /// Fractional beat (e.g. 12.37 → beat 12, 37% through). 0 if silent.
    var beat: Double {
        guard isPlaying, let p = position?() else { return 0 }
        return p * bpm / 60
    }
    /// 0...1 phase within the current beat.
    var beatPhase: Double { beat - floor(beat) }
    /// Sharp 1→0 pulse at each beat (for nods/flashes).
    var beatPulse: Double { isPlaying ? exp(-beatPhase * 6) * energy : 0 }
}
