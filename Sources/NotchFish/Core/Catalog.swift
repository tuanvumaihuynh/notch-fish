import AppKit
import SwiftUI

// MARK: - Rarity

enum Rarity: Int, Codable, CaseIterable, Comparable {
    case common, uncommon, rare, epic, legendary, mythic

    static func < (a: Rarity, b: Rarity) -> Bool { a.rawValue < b.rawValue }

    var name: String { ["Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic"][rawValue] }
    var baseWeight: Double { [60, 25, 10, 4, 0.9, 0.1][rawValue] }
    var next: Rarity { Rarity(rawValue: min(rawValue + 1, Rarity.mythic.rawValue))! }
    /// Clicks needed to land a fish of this rarity.
    var reelHits: Int { [1, 1, 2, 2, 3, 4][rawValue] }

    var hex: UInt32 { [0xB8C0CC, 0x5BD46A, 0x4DA3FF, 0xB46BFF, 0xFFB627, 0xFF4F9A][rawValue] }
    var nsColor: NSColor { NSColor(hex: hex) }
    var color: Color { Color(nsColor) }
}

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

// MARK: - Species

enum TimeWindow: String, Codable { case any, day, night }

/// Visual template; the scene draws pixel art per shape tinted with `color`/`accent`.
enum FishShape: String, Codable, CaseIterable {
    case small, round, long, flat, eel, shark, jelly, crab, clam, chest, boot
}

struct Species: Identifiable, Hashable {
    let id: String
    let name: String
    let rarity: Rarity
    let baseValue: Int
    let weightKg: ClosedRange<Double>
    let time: TimeWindow
    let shape: FishShape
    let color: UInt32
    let accent: UInt32
    let flavor: String
    var isBoss = false
    var isChest = false
    var givesPearl = false

    static func == (a: Species, b: Species) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

enum Catalog {
    static let species: [Species] = [
        // Common
        .init(id: "minnow", name: "Minnow", rarity: .common, baseValue: 2, weightKg: 0.01...0.05, time: .any, shape: .small, color: 0xA9B4C2, accent: 0x6C7A89, flavor: "Small, shiny, everywhere."),
        .init(id: "sardine", name: "Sardine", rarity: .common, baseValue: 3, weightKg: 0.05...0.2, time: .any, shape: .small, color: 0x6FA8DC, accent: 0x2E5C8A, flavor: "Comes in tins and in schools."),
        .init(id: "perch", name: "Perch", rarity: .common, baseValue: 4, weightKg: 0.2...1.2, time: .day, shape: .round, color: 0x9BC53D, accent: 0xE07A1F, flavor: "Striped and stubborn."),
        .init(id: "bluegill", name: "Bluegill", rarity: .common, baseValue: 4, weightKg: 0.1...0.6, time: .any, shape: .round, color: 0x3D7EBF, accent: 0xF2C14E, flavor: "A pond classic."),
        .init(id: "boot", name: "Old Boot", rarity: .common, baseValue: 1, weightKg: 0.4...1.0, time: .any, shape: .boot, color: 0x6B4A2F, accent: 0x3A2818, flavor: "Someone's missing this."),
        // Uncommon
        .init(id: "clam", name: "Pearl Clam", rarity: .uncommon, baseValue: 6, weightKg: 0.1...0.5, time: .any, shape: .clam, color: 0xE8D9C4, accent: 0xFFFFFF, flavor: "Sometimes hides a pearl.", givesPearl: true),
        .init(id: "mackerel", name: "Mackerel", rarity: .uncommon, baseValue: 10, weightKg: 0.3...1.5, time: .any, shape: .long, color: 0x2F6690, accent: 0x9DD9D2, flavor: "Fast and slippery."),
        .init(id: "trout", name: "Rainbow Trout", rarity: .uncommon, baseValue: 11, weightKg: 0.5...3.0, time: .day, shape: .long, color: 0x7FB069, accent: 0xF48FB1, flavor: "Every color, slightly."),
        .init(id: "puffer", name: "Pufferfish", rarity: .uncommon, baseValue: 12, weightKg: 0.2...1.0, time: .any, shape: .round, color: 0xF2D16B, accent: 0x8C6D1F, flavor: "Do not squeeze."),
        .init(id: "crab", name: "Grumpy Crab", rarity: .uncommon, baseValue: 9, weightKg: 0.3...1.5, time: .night, shape: .crab, color: 0xE4572E, accent: 0x7A1F0E, flavor: "Pinches the line out of spite."),
        // Rare
        .init(id: "salmon", name: "Salmon", rarity: .rare, baseValue: 28, weightKg: 2...8, time: .day, shape: .long, color: 0xF28C6B, accent: 0xC0C9D1, flavor: "Swims upstream, swims into your notch."),
        .init(id: "lionfish", name: "Lionfish", rarity: .rare, baseValue: 32, weightKg: 0.5...1.3, time: .any, shape: .flat, color: 0xD7263D, accent: 0xFFF1E6, flavor: "Fancy fins, bad attitude."),
        .init(id: "moonjelly", name: "Moon Jelly", rarity: .rare, baseValue: 30, weightKg: 0.1...0.8, time: .night, shape: .jelly, color: 0xC3B1E1, accent: 0x7C5CBF, flavor: "Glows only after dark."),
        .init(id: "catfish", name: "Catfish", rarity: .rare, baseValue: 26, weightKg: 2...15, time: .night, shape: .long, color: 0x5C5346, accent: 0xD9CAB3, flavor: "Whiskers like a wizard."),
        .init(id: "tetra", name: "Ember Tetra", rarity: .rare, baseValue: 34, weightKg: 0.01...0.03, time: .any, shape: .small, color: 0xFF6B35, accent: 0xFFD166, flavor: "Tiny, but burns bright."),
        // Epic
        .init(id: "swordfish", name: "Swordfish", rarity: .epic, baseValue: 95, weightKg: 50...300, time: .day, shape: .long, color: 0x3A6EA5, accent: 0xDDE3EA, flavor: "En garde."),
        .init(id: "angler", name: "Anglerfish", rarity: .epic, baseValue: 110, weightKg: 1...10, time: .night, shape: .round, color: 0x2B2D42, accent: 0xF9F871, flavor: "Brings its own lamp."),
        .init(id: "manta", name: "Manta Ray", rarity: .epic, baseValue: 100, weightKg: 300...1300, time: .any, shape: .flat, color: 0x1F2A44, accent: 0xEDF2F4, flavor: "Glides like a screensaver."),
        .init(id: "koi", name: "Golden Koi", rarity: .epic, baseValue: 120, weightKg: 2...12, time: .any, shape: .round, color: 0xF6AE2D, accent: 0xFFFFFF, flavor: "Said to bring good builds."),
        .init(id: "ghosteel", name: "Ghost Eel", rarity: .epic, baseValue: 105, weightKg: 1...8, time: .night, shape: .eel, color: 0xDDE8F0, accent: 0x7FDBFF, flavor: "You can see right through it."),
        // Legendary
        .init(id: "greatwhite", name: "Great White", rarity: .legendary, baseValue: 380, weightKg: 600...2000, time: .any, shape: .shark, color: 0x8D99AE, accent: 0xFFFFFF, flavor: "You're gonna need a bigger notch."),
        .init(id: "coelacanth", name: "Coelacanth", rarity: .legendary, baseValue: 340, weightKg: 50...90, time: .night, shape: .long, color: 0x264653, accent: 0xE9C46A, flavor: "Thought extinct. Wasn't."),
        .init(id: "abyssquid", name: "Abyssal Squid", rarity: .legendary, baseValue: 360, weightKg: 100...400, time: .night, shape: .jelly, color: 0x8E2C48, accent: 0xFF9EAA, flavor: "Ten arms, zero chill."),
        .init(id: "prismcarp", name: "Prism Carp", rarity: .legendary, baseValue: 320, weightKg: 5...20, time: .day, shape: .round, color: 0x9BF6FF, accent: 0xFFADAD, flavor: "Refracts sunlight into rainbows."),
        // Mythic
        .init(id: "leviathan", name: "Notch Leviathan", rarity: .mythic, baseValue: 1600, weightKg: 9000...20000, time: .any, shape: .eel, color: 0x0B0C10, accent: 0x45F0DF, flavor: "Lives in the black strip. Always has."),
        .init(id: "voidkoi", name: "Void Koi", rarity: .mythic, baseValue: 1400, weightKg: 13...13, time: .night, shape: .round, color: 0x240046, accent: 0xC77DFF, flavor: "Swims between pixels."),
        // Specials
        .init(id: "chest", name: "Sunken Chest", rarity: .epic, baseValue: 150, weightKg: 10...40, time: .any, shape: .chest, color: 0x8B5A2B, accent: 0xFFD166, flavor: "Heavy. Rattles.", isChest: true),
        // Bosses (end of every expedition)
        .init(id: "boss_whiskers", name: "Old Whiskers", rarity: .legendary, baseValue: 500, weightKg: 80...120, time: .any, shape: .long, color: 0x4A3F35, accent: 0xF4D35E, flavor: "Has eaten 400 hooks. Wants one more.", isBoss: true),
        .init(id: "boss_tidequeen", name: "Tide Queen", rarity: .legendary, baseValue: 550, weightKg: 200...260, time: .any, shape: .flat, color: 0x3C1A5B, accent: 0xFFF748, flavor: "Commands the tide. Hates your rod.", isBoss: true),
        .init(id: "boss_deepone", name: "The Deep One", rarity: .legendary, baseValue: 600, weightKg: 900...1400, time: .any, shape: .shark, color: 0x10002B, accent: 0xE0AAFF, flavor: "From below the notch.", isBoss: true),
    ]

    static let byID: [String: Species] = Dictionary(uniqueKeysWithValues: species.map { ($0.id, $0) })
    /// Species that count toward the Fish-dex (everything except bosses).
    static let dexSpecies: [Species] = species.filter { !$0.isBoss }
    static let bosses: [Species] = species.filter { $0.isBoss }
}

// MARK: - Augments (TFT-style picks, reset every expedition)

enum Trait: String, Codable, CaseIterable {
    case ocean, night, gold, combo
    var name: String { ["Ocean", "Night", "Gold", "Combo"][Trait.allCases.firstIndex(of: self)!] }
    var icon: String { ["🌊", "🌙", "💰", "⚡"][Trait.allCases.firstIndex(of: self)!] }
    var hex: UInt32 { [0x4DA3FF, 0xB46BFF, 0xFFC93C, 0xFF6B6B][Trait.allCases.firstIndex(of: self)!] }
    /// Synergy description per breakpoint (2 and 4 augments of this trait).
    var synergy: (two: String, four: String) {
        switch self {
        case .ocean: return ("+10% luck", "+15% double catch")
        case .night: return ("Bites 20% faster", "Rarity ×1.5 all day")
        case .gold: return ("+25% gold", "+60% gold")
        case .combo: return ("Perfect zone +30%", "Streak bonus ×2")
        }
    }
}

struct Augment: Identifiable, Hashable {
    let id: String
    let name: String
    let trait: Trait
    let desc: String
}

enum Augments {
    static let all: [Augment] = [
        .init(id: "doubleHook", name: "Double Hook", trait: .ocean, desc: "15% chance to land 2 fish at once."),
        .init(id: "bigEatsSmall", name: "Big Eats Small", trait: .ocean, desc: "20% chance a bigger fish swallows yours: +1 rarity."),
        .init(id: "deepLine", name: "Deep Line", trait: .ocean, desc: "+30% luck."),
        .init(id: "tideTurner", name: "Tide Turner", trait: .ocean, desc: "Every 5th bite is Rare or better."),
        .init(id: "nightOwl", name: "Night Owl", trait: .night, desc: "18:00–06:00: Rare+ fish ×2 likely. Daytime: +10% luck."),
        .init(id: "moonBait", name: "Moon Bait", trait: .night, desc: "Bites come 30% faster."),
        .init(id: "lantern", name: "Lantern", trait: .night, desc: "Epic+ catches drop +1 extra pearl."),
        .init(id: "ghostCatch", name: "Ghost Catch", trait: .night, desc: "Escaped fish: 40% chance to land anyway at half value."),
        .init(id: "greedy", name: "Greedy", trait: .gold, desc: "+60% gold, but bites 25% slower."),
        .init(id: "treasure", name: "Treasure or Trap", trait: .gold, desc: "12% of bites are Sunken Chests (maybe a Mimic)."),
        .init(id: "compound", name: "Compound Interest", trait: .gold, desc: "+2% gold per catch this expedition (max +60%)."),
        .init(id: "taxFree", name: "Tax Free", trait: .gold, desc: "+30% gold; upgrades 15% cheaper."),
        .init(id: "streak", name: "Perfect Streak", trait: .combo, desc: "+8% gold per consecutive Perfect (max +80%)."),
        .init(id: "reflex", name: "Quick Reflex", trait: .combo, desc: "+1.0s to react to bites."),
        .init(id: "autoPerfect", name: "Muscle Memory", trait: .combo, desc: "25% of hits count as Perfect automatically."),
        .init(id: "frenzy", name: "Frenzy", trait: .combo, desc: "3 Perfects in a row: next 3 bites are instant."),
    ]
    static let byID: [String: Augment] = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
}

// MARK: - Gacha items (lures & pets, bought with pearls)

enum GachaKind: String, Codable { case lure, pet }

struct GachaItem: Identifiable, Hashable {
    let id: String
    let name: String
    let kind: GachaKind
    let rarity: Rarity   // rare / epic / legendary
    let emoji: String
    /// Effect text; `%@` is replaced by the per-star value.
    let effect: (Int) -> String

    static func == (a: GachaItem, b: GachaItem) -> Bool { a.id == b.id }
    func hash(into h: inout Hasher) { h.combine(id) }
}

enum Gacha {
    static let pullCost = 10
    static let tenPullCost = 90
    static let maxStars = 5
    static let epicPity = 10
    static let legendPity = 40

    static let items: [GachaItem] = [
        .init(id: "glowLure", name: "Glow Lure", kind: .lure, rarity: .rare, emoji: "🪔", effect: { "Night luck +\($0 * 15)%" }),
        .init(id: "spinner", name: "Spinner", kind: .lure, rarity: .rare, emoji: "🌀", effect: { "Bites \($0 * 5)% faster" }),
        .init(id: "feather", name: "Feather Jig", kind: .lure, rarity: .rare, emoji: "🪶", effect: { "+\(String(format: "%.1f", Double($0) * 0.2))s reaction" }),
        .init(id: "goldenHook", name: "Golden Hook", kind: .lure, rarity: .epic, emoji: "🪝", effect: { "+\($0 * 8)% gold" }),
        .init(id: "krakenLure", name: "Kraken Lure", kind: .lure, rarity: .legendary, emoji: "🦑", effect: { "Mythic chance ×\(String(format: "%.1f", 1 + Double($0) * 0.5))" }),
        .init(id: "seagull", name: "Seagull", kind: .pet, rarity: .rare, emoji: "🐦", effect: { "\(8 + $0 * 2)% chance to steal bonus gold" }),
        .init(id: "otter", name: "Otter", kind: .pet, rarity: .epic, emoji: "🦦", effect: { "Perfect zone +\($0 * 10)%" }),
        .init(id: "cat", name: "Dock Cat", kind: .pet, rarity: .epic, emoji: "🐈", effect: { "Auto-reels missed bites at \(55 + $0 * 5)% value" }),
        .init(id: "pelican", name: "Pelican", kind: .pet, rarity: .legendary, emoji: "🦩", effect: { "+\($0 * 4)% double catch" }),
    ]
    static let byID: [String: GachaItem] = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
}

// MARK: - Permanent upgrades (gold)

enum UpgradeKind: String, Codable, CaseIterable, Identifiable {
    case rod, bait, line, luck, bucket
    var id: String { rawValue }
    var name: String { ["Rod", "Bait", "Line", "Luck", "Bucket"][UpgradeKind.allCases.firstIndex(of: self)!] }
    var emoji: String { ["🎣", "🪱", "🧵", "🍀", "🪣"][UpgradeKind.allCases.firstIndex(of: self)!] }
    var effect: String {
        switch self {
        case .rod: return "Fewer fish slip away"
        case .bait: return "Fish bite more often"
        case .line: return "+10% gold per fish"
        case .luck: return "Rarer fish"
        case .bucket: return "+1h of catching while away"
        }
    }
    var baseCost: Double { [60, 50, 75, 120, 200][UpgradeKind.allCases.firstIndex(of: self)!] }
    var maxLevel: Int { [10, 15, 15, 15, 8][UpgradeKind.allCases.firstIndex(of: self)!] }
}
