import Foundation
import Combine

// MARK: - Engine types

/// The fisher runs on its own. The only (optional) interaction is clicking a Lucky Bite.
enum Phase {
    /// Line in the water, waiting for a bite. `total` varies per cast (jitter).
    case waiting(remaining: Double, total: Double)
    /// Something bit; the fisher is pulling it in automatically (short animation beat).
    case hooking(species: Species, remaining: Double, total: Double)
    /// A Lucky Bite: the notch glows; a click within the window claims a bonus. Ignoring it is fine.
    case lucky(species: Species, remaining: Double, total: Double)
    /// Showing the outcome of the last cast (caught or missed) before recasting.
    case result(remaining: Double)
}

enum PhaseKind: Equatable { case waiting, hooking, lucky, result }

struct CatchResult: Identifiable, Codable {
    var id = UUID()
    let speciesID: String
    let weightKg: Double
    let gold: Int
    let lucky: Bool       // claimed by a click
    let isNew: Bool       // first time in the Fish-dex
    let date: Date
    var species: Species { Catalog.byID[speciesID] ?? Catalog.species[0] }
}

struct OfflineReport: Identifiable {
    let id = UUID()
    let hours: Double
    let gold: Int
    let fish: Int
}

enum GameEvent {
    case cast
    case bite(Species)               // a fish is on the line (hooking or lucky)
    case luckyStarted(Species)
    case luckyClaimed(Species)
    case caught(CatchResult)
    case missed(Species)             // slipped away
    case upgraded(UpgradeKind)
    case skinChanged(String)
}

struct DexEntry: Codable {
    var count = 0
    var bestKg = 0.0
    var firstCaught: Date?
}

struct DayStats: Codable {
    var day = ""
    var catches = 0
    var misses = 0
    var gold = 0
}

// MARK: - Game

/// Single source of truth. The platform ticks `tick(_:)` at ~30Hz; the scene reads `phase` every frame.
/// UI observes the @Published values.
final class Game: ObservableObject {
    // Progression (persistent)
    @Published var gold = 0
    @Published var upgrades: [UpgradeKind: Int] = [:]
    @Published var dex: [String: DexEntry] = [:]
    @Published var totalCatches = 0
    @Published var totalMisses = 0
    @Published var recent: [CatchResult] = []      // newest first, max 50
    @Published var today = DayStats()
    @Published var ownedSkins: Set<String> = [Skins.defaultID]
    @Published var equippedSkin: String = Skins.defaultID

    // Transient
    @Published var lastCatch: CatchResult?
    @Published var offlineReport: OfflineReport?
    @Published private(set) var phaseKind: PhaseKind = .waiting
    @Published var cameraPaused = false
    @Published var userPaused = false
    var isPaused: Bool { cameraPaused || userPaused }

    /// Not published (changes every frame).
    private(set) var phase: Phase = .waiting(remaining: 4, total: 4)

    private var listeners: [(GameEvent) -> Void] = []
    var lastSeen = Date()

    static let recentLimit = 50
    static let luckyWindow = 12.0

    init() {}

    func on(_ listener: @escaping (GameEvent) -> Void) { listeners.append(listener) }
    private func emit(_ e: GameEvent) { listeners.forEach { $0(e) } }

    // MARK: Derived stats

    func level(_ k: UpgradeKind) -> Int { upgrades[k] ?? 0 }

    var isNight: Bool { let h = Calendar.current.component(.hour, from: Date()); return h >= 18 || h < 6 }

    /// Average seconds between bites.
    var meanWait: Double { max(10, 45 * pow(0.93, Double(level(.bait)))) }

    /// Base chance a hooked fish slips away; rarer fish are slipperier.
    var baseMissChance: Double { max(0.06, 0.28 * pow(0.88, Double(level(.rod)))) }
    func missChance(_ s: Species) -> Double { min(0.6, baseMissChance + 0.03 * Double(s.rarity.rawValue)) }

    /// DEPRECATED (Pomodoro removed); no effect.
    @Published var focusBonusActive = false
    var goldMultiplier: Double { 1 + 0.10 * Double(level(.line)) }
    var luck: Double { 0.12 * Double(level(.luck)) }
    var offlineCapHours: Double { 2 + Double(level(.bucket)) }

    func upgradeCost(_ k: UpgradeKind) -> Int { Int((k.baseCost * pow(1.8, Double(level(k)))).rounded()) }
    func canBuy(_ k: UpgradeKind) -> Bool { level(k) < k.maxLevel && gold >= upgradeCost(k) }

    var dexCaughtCount: Int { Catalog.dexSpecies.filter { (dex[$0.id]?.count ?? 0) > 0 }.count }

    // MARK: Actions

    func buy(_ k: UpgradeKind) {
        guard canBuy(k) else { return }
        gold -= upgradeCost(k)
        upgrades[k, default: 0] += 1
        emit(.upgraded(k))
    }

    func togglePause() { userPaused.toggle() }

    // MARK: Skins

    func owns(_ skin: Skin) -> Bool { ownedSkins.contains(skin.id) }
    func canBuy(_ skin: Skin) -> Bool { !owns(skin) && gold >= skin.price }

    func buy(_ skin: Skin) {
        guard canBuy(skin) else { return }
        gold -= skin.price
        ownedSkins.insert(skin.id)
        equippedSkin = skin.id
        emit(.skinChanged(skin.id))
    }

    func equip(_ skin: Skin) {
        guard owns(skin), equippedSkin != skin.id else { return }
        equippedSkin = skin.id
        emit(.skinChanged(skin.id))
    }

    /// Click on the notch during a Lucky Bite. Returns true if it claimed one.
    @discardableResult
    func claimLucky() -> Bool {
        guard !isPaused, case .lucky(let s, _, _) = phase else { return false }
        emit(.luckyClaimed(s))
        land(s, lucky: true)
        return true
    }

    // MARK: Tick

    func tick(_ dt: Double) {
        guard !isPaused else { return }
        switch phase {
        case .waiting(let r, let total):
            let left = r - dt
            if left <= 0 { bite() } else { phase = .waiting(remaining: left, total: total) }
        case .hooking(let s, let r, let total):
            let left = r - dt
            if left <= 0 { resolve(s) } else { phase = .hooking(species: s, remaining: left, total: total) }
        case .lucky(let s, let r, let total):
            let left = r - dt
            if left <= 0 { resolve(s) } else { phase = .lucky(species: s, remaining: left, total: total) }
        case .result(let r):
            let left = r - dt
            if left <= 0 { cast() } else { phase = .result(remaining: left) }
        }
    }

    // MARK: State machine

    private func setPhase(_ p: Phase) {
        phase = p
        let k: PhaseKind
        switch p {
        case .waiting: k = .waiting
        case .hooking: k = .hooking
        case .lucky: k = .lucky
        case .result: k = .result
        }
        if phaseKind != k { phaseKind = k }
    }

    /// Jittered wait: log-normal around the mean, plus occasional quick follow-ups and long lulls.
    func nextWait() -> Double {
        let mean = meanWait
        let roll = Double.random(in: 0..<1)
        if roll < 0.08 { return Double.random(in: 4...9) }                    // a school passes by
        if roll < 0.14 { return mean * Double.random(in: 2.0...3.0) }         // quiet water
        let z = gaussian()
        return min(mean * 2.5, max(mean * 0.35, mean * exp(0.4 * z - 0.08)))
    }

    private func gaussian() -> Double {
        let u1 = Double.random(in: Double.ulpOfOne..<1), u2 = Double.random(in: 0..<1)
        return sqrt(-2 * log(u1)) * cos(2 * .pi * u2)
    }

    private func cast() {
        let t = nextWait()
        setPhase(.waiting(remaining: t, total: t))
        emit(.cast)
    }

    private func bite() {
        let s = rollSpecies()
        emit(.bite(s))
        let isLucky = (s.rarity >= .epic && Double.random(in: 0..<1) < 0.5) || Double.random(in: 0..<1) < 0.02
        if isLucky {
            setPhase(.lucky(species: s, remaining: Game.luckyWindow, total: Game.luckyWindow))
            emit(.luckyStarted(s))
        } else {
            let t = Double.random(in: 1.4...2.4)
            setPhase(.hooking(species: s, remaining: t, total: t))
        }
    }

    private func resolve(_ s: Species) {
        if Double.random(in: 0..<1) < missChance(s) {
            totalMisses += 1
            rollDay(); today.misses += 1
            emit(.missed(s))
            setPhase(.result(remaining: 1.6))
        } else {
            land(s, lucky: false)
        }
    }

    private func rollSpecies() -> Species {
        let weights = Rarity.allCases.map { r -> Double in r.baseWeight * (1 + luck * Double(r.rawValue)) }
        var roll = Double.random(in: 0..<weights.reduce(0, +))
        var rarity = Rarity.common
        for (i, w) in weights.enumerated() {
            if roll < w { rarity = Rarity(rawValue: i)!; break }
            roll -= w
        }
        let night = isNight
        let pool = Catalog.species.filter {
            !$0.isBoss && !$0.isChest && $0.rarity == rarity && ($0.time == .any || ($0.time == .night) == night)
        }
        return pool.randomElement()
            ?? Catalog.species.first { $0.rarity == rarity && !$0.isBoss && !$0.isChest }
            ?? Catalog.species[0]
    }

    private func land(_ s: Species, lucky: Bool) {
        let w = Double.random(in: s.weightKg)
        let span = s.weightKg.upperBound - s.weightKg.lowerBound
        let size = span > 0 ? 0.8 + 0.6 * (w - s.weightKg.lowerBound) / span : 1
        var value = Double(s.baseValue) * size * goldMultiplier
        if lucky { value *= 2 }
        let g = max(1, Int(value.rounded()))

        let isNew = (dex[s.id]?.count ?? 0) == 0
        var e = dex[s.id] ?? DexEntry()
        e.count += 1
        e.bestKg = max(e.bestKg, w)
        if e.firstCaught == nil { e.firstCaught = Date() }
        dex[s.id] = e

        gold += g
        totalCatches += 1
        rollDay(); today.catches += 1; today.gold += g

        let r = CatchResult(speciesID: s.id, weightKg: w, gold: g, lucky: lucky, isNew: isNew, date: Date())
        lastCatch = r
        recent.insert(r, at: 0)
        if recent.count > Game.recentLimit { recent.removeLast(recent.count - Game.recentLimit) }
        emit(.caught(r))
        setPhase(.result(remaining: 2.2))
    }

    private func rollDay() {
        let d = Game.dayString(Date())
        if today.day != d { today = DayStats(day: d) }
    }

    static func dayString(_ date: Date) -> String {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }

    // MARK: Offline

    /// Call on launch and on wake.
    func applyOffline(now: Date = Date()) {
        let elapsed = now.timeIntervalSince(lastSeen)
        lastSeen = now
        guard elapsed > 300 else { return }
        let hours = min(elapsed / 3600, offlineCapHours)
        let fish = Int(3600 / (meanWait + 3) * hours * 0.35 * (1 - baseMissChance))
        let g = Int(Double(fish) * 5 * goldMultiplier * (1 + luck))
        guard fish > 0 else { return }
        gold += g
        totalCatches += fish
        offlineReport = OfflineReport(hours: hours, gold: g, fish: fish)
    }

    // MARK: Persistence

    private struct Save: Codable {
        var gold: Int
        var upgrades: [String: Int]
        var dex: [String: DexEntry]
        var totalCatches: Int, totalMisses: Int
        var recent: [CatchResult]
        var today: DayStats
        var lastSeen: Date
        var ownedSkins: [String]?
        var equippedSkin: String?
    }

    static var saveURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("NotchFish", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("save-v2.json")
    }

    func save() {
        lastSeen = Date()
        let s = Save(gold: gold, upgrades: Dictionary(uniqueKeysWithValues: upgrades.map { ($0.key.rawValue, $0.value) }),
                     dex: dex, totalCatches: totalCatches, totalMisses: totalMisses, recent: recent,
                     today: today, lastSeen: lastSeen, ownedSkins: Array(ownedSkins), equippedSkin: equippedSkin)
        if let data = try? JSONEncoder().encode(s) { try? data.write(to: Game.saveURL, options: .atomic) }
    }

    static func load() -> Game {
        let g = Game()
        if let data = try? Data(contentsOf: saveURL), let s = try? JSONDecoder().decode(Save.self, from: data) {
            g.gold = s.gold
            g.upgrades = Dictionary(uniqueKeysWithValues: s.upgrades.compactMap { k, v in UpgradeKind(rawValue: k).map { ($0, v) } })
            g.dex = s.dex; g.totalCatches = s.totalCatches; g.totalMisses = s.totalMisses
            g.recent = s.recent; g.today = s.today; g.lastSeen = s.lastSeen
            g.lastCatch = s.recent.first
            g.ownedSkins = Set(s.ownedSkins ?? []).union([Skins.defaultID]).filter { Skins.byID[$0] != nil }
            g.equippedSkin = s.equippedSkin.flatMap { g.ownedSkins.contains($0) ? $0 : nil } ?? Skins.defaultID
        }
        return g
    }

    func reset() {
        gold = 0; upgrades = [:]; dex = [:]; totalCatches = 0; totalMisses = 0
        recent = []; today = DayStats(); lastCatch = nil
        ownedSkins = [Skins.defaultID]; equippedSkin = Skins.defaultID; emit(.skinChanged(Skins.defaultID))
        setPhase(.waiting(remaining: 3, total: 3))
        save()
    }

    #if DEBUG
    func debugGrant() { gold += 50_000 }
    /// Skip straight to the next bite.
    func debugBiteNow() { if case .waiting = phase { setPhase(.waiting(remaining: 0.1, total: 0.1)) } }
    #endif
}
