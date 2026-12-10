import Foundation
import Combine

// MARK: - Engine types

struct Reel {
    var species: Species
    var weightKg: Double
    var needle: Double = 0.0        // 0...1, ping-pongs
    var direction: Double = 1
    var speed: Double               // needle units per second
    var zoneCenter: Double          // 0...1
    var zoneWidth: Double           // full width of hit zone
    var perfectWidth: Double        // full width of perfect zone (centered in hit zone)
    var hits = 0
    var needed: Int
    var perfects = 0
    var misses = 0
    var timeLeft: Double
    var timeTotal: Double
}

enum Phase {
    case waiting(remaining: Double, total: Double)
    case bite(species: Species, remaining: Double, total: Double)
    case reeling(Reel)
    case result(remaining: Double)
}

enum PhaseKind: Equatable { case waiting, bite, reeling, result }

struct CatchResult: Identifiable {
    let id = UUID()
    let species: Species
    let weightKg: Double
    let gold: Int
    let pearls: Int
    let count: Int          // 2 on double catch
    let perfect: Bool       // every hit was perfect
    let auto: Bool          // landed by pet / ghost catch
    let isNew: Bool         // first time in dex
    let mimic: Bool         // chest that turned out to be a mimic (gold == 0)
}

struct RunSummary: Identifiable {
    let id = UUID()
    let number: Int
    let catches: Int
    let gold: Int
    let pearls: Int
    let bossCaught: Bool
    let bossName: String
    let augments: [String]
}

struct OfflineReport: Identifiable {
    let id = UUID()
    let hours: Double
    let gold: Int
    let fish: Int
}

struct GachaPull: Identifiable {
    let id = UUID()
    let item: GachaItem
    let isNew: Bool
    let stars: Int      // stars after this pull
}

enum GameEvent {
    case cast
    case bite(Species)
    case reelStart(Species)
    case reelHit(perfect: Bool)
    case reelMiss
    case caught(CatchResult)
    case escaped(Species)
    case augmentOffered
    case bossIncoming(Species)
    case runEnded(RunSummary)
    case pulled([GachaPull])
    case upgraded(UpgradeKind)
}

struct RunState: Codable {
    var number = 1
    var casts = 0              // resolved bites this run (catch or escape)
    var catches = 0
    var gold = 0
    var pearls = 0
    var augments: [String] = []
    var perfectStreak = 0
    var frenzyLeft = 0
    var offersTaken: [Int] = []  // cast milestones already offered
    var bossSpecies: String?
}

struct DexEntry: Codable {
    var count = 0
    var bestKg = 0.0
}

// MARK: - Game

/// Single source of truth: progression, expedition (run), and the fishing state machine.
/// UI observes the @Published values; the scene reads `phase` every frame;
/// the platform layer ticks `tick(_:)` at ~30Hz and routes input to `press()`.
final class Game: ObservableObject {
    // Persistent progression
    @Published var gold = 0
    @Published var pearls = 20
    @Published var upgrades: [UpgradeKind: Int] = [:]
    @Published var dex: [String: DexEntry] = [:]
    @Published var owned: [String: Int] = [:]          // gacha item id -> stars
    @Published var equippedLure: String?
    @Published var equippedPet: String?
    @Published var pityEpic = 0
    @Published var pityLegend = 0
    @Published var totalCatches = 0
    @Published var runsCompleted = 0
    @Published var bossesCaught = 0

    // Expedition
    @Published var run = RunState()
    @Published var offer: [Augment]?                     // pending augment pick
    @Published var offerRerolled = false
    @Published var lastCatch: CatchResult?
    @Published var lastRun: RunSummary?
    @Published var offlineReport: OfflineReport?
    @Published var phaseKind: PhaseKind = .waiting

    /// Paused by camera-in-use or the user. Engine stops ticking.
    @Published var cameraPaused = false
    @Published var userPaused = false
    var isPaused: Bool { cameraPaused || userPaused }

    /// Not published (changes every frame). Scene reads directly.
    private(set) var phase: Phase = .waiting(remaining: 3, total: 3)

    private var listeners: [(GameEvent) -> Void] = []
    var lastSeen = Date()
    var lastDaily = ""

    static let castsPerRun = 30
    static let offerAt = [3, 10, 20]
    static let rerollCost = 2

    init() {}

    func on(_ listener: @escaping (GameEvent) -> Void) { listeners.append(listener) }
    private func emit(_ e: GameEvent) { listeners.forEach { $0(e) } }

    // MARK: Derived stats

    func level(_ k: UpgradeKind) -> Int { upgrades[k] ?? 0 }
    func has(_ augment: String) -> Bool { run.augments.contains(augment) }
    func traitCount(_ t: Trait) -> Int { run.augments.compactMap { Augments.byID[$0] }.filter { $0.trait == t }.count }
    func traitTier(_ t: Trait) -> Int { let c = traitCount(t); return c >= 4 ? 2 : c >= 2 ? 1 : 0 }
    func stars(_ item: String) -> Int { owned[item] ?? 0 }
    private func lureStars(_ id: String) -> Int { equippedLure == id ? stars(id) : 0 }
    private func petStars(_ id: String) -> Int { equippedPet == id ? stars(id) : 0 }

    var isNight: Bool { let h = Calendar.current.component(.hour, from: Date()); return h >= 18 || h < 6 }

    var waitTime: Double {
        var t = 40 * pow(0.93, Double(level(.bait)))
        if has("moonBait") { t *= 0.7 }
        if has("greedy") { t *= 1.25 }
        if traitTier(.night) >= 1 { t *= 0.8 }
        t *= 1 - 0.05 * Double(lureStars("spinner"))
        return max(8, t)
    }

    var reactionWindow: Double {
        var w = 2.5 + 0.15 * Double(level(.line))
        if has("reflex") { w += 1.0 }
        w += 0.2 * Double(lureStars("feather"))
        return w
    }

    var zoneWidth: Double { min(0.5, 0.22 + 0.02 * Double(level(.rod))) }

    var perfectWidth: Double {
        var p = zoneWidth * 0.3
        if traitTier(.combo) >= 1 { p *= 1.3 }
        p *= 1 + 0.1 * Double(petStars("otter"))
        return min(zoneWidth, p)
    }

    func needleSpeed(for r: Rarity, boss: Bool) -> Double {
        let s = 1.1 * (1 + 0.15 * Double(r.rawValue)) * (boss ? 1.25 : 1) * max(0.5, 1 - 0.03 * Double(level(.line)))
        return s
    }

    var luck: Double {
        var l = 0.12 * Double(level(.luck))
        if traitTier(.ocean) >= 1 { l += 0.1 }
        if has("deepLine") { l += 0.3 }
        if has("nightOwl") && !isNight { l += 0.1 }
        if isNight { l += 0.15 * Double(lureStars("glowLure")) }
        return l
    }

    var goldMultiplier: Double {
        var m = 1.0
        if traitTier(.gold) == 1 { m += 0.25 }
        if traitTier(.gold) == 2 { m += 0.6 }
        if has("greedy") { m += 0.6 }
        if has("taxFree") { m += 0.3 }
        if has("compound") { m += min(0.6, 0.02 * Double(run.catches)) }
        if has("streak") {
            let per = traitTier(.combo) >= 2 ? 0.16 : 0.08
            m += min(per * 10, per * Double(run.perfectStreak))
        }
        m += 0.08 * Double(lureStars("goldenHook"))
        return m
    }

    var doubleCatchChance: Double {
        var c = 0.0
        if has("doubleHook") { c += 0.15 }
        if traitTier(.ocean) >= 2 { c += 0.15 }
        c += 0.04 * Double(petStars("pelican"))
        return c
    }

    func upgradeCost(_ k: UpgradeKind) -> Int {
        let base = k.baseCost * pow(1.8, Double(level(k)))
        return Int((base * (has("taxFree") ? 0.85 : 1)).rounded())
    }

    func canBuy(_ k: UpgradeKind) -> Bool { level(k) < k.maxLevel && gold >= upgradeCost(k) }

    /// 0...1 progress through the expedition.
    var runProgress: Double { Double(run.casts) / Double(Game.castsPerRun) }
    var bossIsNext: Bool { run.casts == Game.castsPerRun - 1 }
    var offlineCapHours: Double { 2 + Double(level(.bucket)) }

    // MARK: Actions (UI)

    func buy(_ k: UpgradeKind) {
        guard canBuy(k) else { return }
        gold -= upgradeCost(k)
        upgrades[k, default: 0] += 1
        emit(.upgraded(k))
    }

    func pickAugment(_ index: Int) {
        guard let o = offer, o.indices.contains(index) else { return }
        run.augments.append(o[index].id)
        offer = nil
        offerRerolled = false
    }

    var canReroll: Bool { offer != nil && !offerRerolled && pearls >= Game.rerollCost }

    func rerollOffer() {
        guard canReroll else { return }
        pearls -= Game.rerollCost
        offerRerolled = true
        offer = makeOffer()
    }

    func equip(_ itemID: String) {
        guard let item = Gacha.byID[itemID], stars(itemID) > 0 else { return }
        switch item.kind {
        case .lure: equippedLure = equippedLure == itemID ? nil : itemID
        case .pet: equippedPet = equippedPet == itemID ? nil : itemID
        }
    }

    @discardableResult
    func pull(_ count: Int) -> [GachaPull] {
        let cost = count >= 10 ? Gacha.tenPullCost : Gacha.pullCost * count
        guard pearls >= cost else { return [] }
        pearls -= cost
        var results: [GachaPull] = []
        for _ in 0..<count {
            pityEpic += 1; pityLegend += 1
            var rarity: Rarity
            let roll = Double.random(in: 0..<1)
            rarity = roll < 0.05 ? .legendary : roll < 0.30 ? .epic : .rare
            if pityLegend >= Gacha.legendPity { rarity = .legendary }
            else if pityEpic >= Gacha.epicPity && rarity < .epic { rarity = .epic }
            if rarity >= .epic { pityEpic = 0 }
            if rarity == .legendary { pityLegend = 0 }
            let pool = Gacha.items.filter { $0.rarity == rarity }
            let item = pool.randomElement()!
            let before = stars(item.id)
            if before < Gacha.maxStars { owned[item.id] = before + 1 } else { pearls += 3 } // max stars refund
            if before == 0 {
                if item.kind == .lure && equippedLure == nil { equippedLure = item.id }
                if item.kind == .pet && equippedPet == nil { equippedPet = item.id }
            }
            results.append(GachaPull(item: item, isNew: before == 0, stars: stars(item.id)))
        }
        emit(.pulled(results))
        return results
    }

    func togglePause() { userPaused.toggle() }

    // MARK: Input

    /// Single input entry point: click on the strip, global hotkey, or Space in focus mode.
    func press() {
        guard !isPaused else { return }
        switch phase {
        case .bite(let species, _, _):
            startReel(species)
        case .reeling(var reel):
            let dist = abs(reel.needle - reel.zoneCenter)
            if dist <= reel.zoneWidth / 2 {
                var perfect = dist <= reel.perfectWidth / 2
                if !perfect && has("autoPerfect") && Double.random(in: 0..<1) < 0.25 { perfect = true }
                reel.hits += 1
                if perfect { reel.perfects += 1 }
                emit(.reelHit(perfect: perfect))
                if reel.hits >= reel.needed {
                    land(reel, auto: false, valueScale: 1)
                } else {
                    reel.zoneCenter = Double.random(in: 0.2...0.8)
                    reel.speed *= 1.12
                    if !reel.species.isBoss { reel.timeLeft = reel.timeTotal }
                    phase = .reeling(reel)
                }
            } else {
                reel.misses += 1
                emit(.reelMiss)
                if reel.species.isBoss {
                    reel.hits = max(0, reel.hits - 1)
                    phase = .reeling(reel)
                } else {
                    escape(reel.species, weight: reel.weightKg)
                }
            }
        default:
            break
        }
    }

    // MARK: Tick

    func tick(_ dt: Double) {
        guard !isPaused else { return }
        switch phase {
        case .waiting(let remaining, let total):
            let r = remaining - dt
            if r <= 0 { startBite() } else { phase = .waiting(remaining: r, total: total) }
        case .bite(let species, let remaining, let total):
            let r = remaining - dt
            if r <= 0.35, petStars("cat") > 0 {
                let reel = makeReel(species)
                land(reel, auto: true, valueScale: 0.55 + 0.05 * Double(petStars("cat")))
            } else if r <= 0 {
                escape(species, weight: species.weightKg.lowerBound)
            } else {
                phase = .bite(species: species, remaining: r, total: total)
            }
        case .reeling(var reel):
            reel.needle += reel.direction * reel.speed * dt
            if reel.needle >= 1 { reel.needle = 1; reel.direction = -1 }
            if reel.needle <= 0 { reel.needle = 0; reel.direction = 1 }
            reel.timeLeft -= dt
            if reel.timeLeft <= 0 { escape(reel.species, weight: reel.weightKg) } else { phase = .reeling(reel) }
        case .result(let remaining):
            let r = remaining - dt
            if r <= 0 { cast() } else { phase = .result(remaining: r) }
        }
    }

    // MARK: State machine internals

    private func setPhase(_ p: Phase) {
        phase = p
        let k: PhaseKind
        switch p {
        case .waiting: k = .waiting
        case .bite: k = .bite
        case .reeling: k = .reeling
        case .result: k = .result
        }
        if phaseKind != k { phaseKind = k }
    }

    private func cast() {
        var t = waitTime * Double.random(in: 0.75...1.25)
        if run.frenzyLeft > 0 { run.frenzyLeft -= 1; t = 0.4 }
        if bossIsNext { t = 2.5 }
        setPhase(.waiting(remaining: t, total: t))
        emit(.cast)
    }

    private func startBite() {
        let species: Species
        if bossIsNext {
            let boss = run.bossSpecies.flatMap { Catalog.byID[$0] } ?? Catalog.bosses.randomElement()!
            species = boss
            emit(.bossIncoming(boss))
        } else {
            species = rollSpecies()
        }
        let w = species.isBoss ? reactionWindow + 2 : reactionWindow
        setPhase(.bite(species: species, remaining: w, total: w))
        emit(.bite(species))
    }

    private func rollSpecies() -> Species {
        if has("treasure") && Double.random(in: 0..<1) < 0.12 { return Catalog.byID["chest"]! }
        var weights = Rarity.allCases.map { r -> Double in
            var w = r.baseWeight * (1 + luck * Double(r.rawValue))
            if r >= .rare && has("nightOwl") && isNight { w *= 2 }
            if r >= .rare && traitTier(.night) >= 2 { w *= 1.5 }
            if r == .mythic { w *= 1 + 0.5 * Double(lureStars("krakenLure")) }
            return w
        }
        if has("tideTurner") && (run.casts + 1) % 5 == 0 {
            for i in 0..<Rarity.rare.rawValue { weights[i] = 0 }
        }
        var roll = Double.random(in: 0..<weights.reduce(0, +))
        var rarity = Rarity.common
        for (i, w) in weights.enumerated() {
            if roll < w { rarity = Rarity(rawValue: i)!; break }
            roll -= w
        }
        if has("bigEatsSmall") && Double.random(in: 0..<1) < 0.2 { rarity = rarity.next }
        let night = isNight
        let pool = Catalog.species.filter {
            !$0.isBoss && !$0.isChest && $0.rarity == rarity &&
            ($0.time == .any || ($0.time == .night) == night)
        }
        return pool.randomElement() ?? Catalog.species.first { $0.rarity == rarity && !$0.isBoss && !$0.isChest }!
    }

    private func makeReel(_ s: Species) -> Reel {
        let weight = Double.random(in: s.weightKg)
        let needed = s.isBoss ? 5 : s.rarity.reelHits
        let time = s.isBoss ? 14.0 : 4.0
        return Reel(species: s, weightKg: weight, speed: needleSpeed(for: s.rarity, boss: s.isBoss),
                    zoneCenter: Double.random(in: 0.25...0.75), zoneWidth: zoneWidth,
                    perfectWidth: perfectWidth, needed: needed, timeLeft: time, timeTotal: time)
    }

    private func startReel(_ s: Species) {
        setPhase(.reeling(makeReel(s)))
        emit(.reelStart(s))
    }

    private func land(_ reel: Reel, auto: Bool, valueScale: Double) {
        let s = reel.species
        let allPerfect = !auto && reel.perfects == reel.hits && reel.hits > 0
        if !auto {
            if allPerfect { run.perfectStreak += 1 } else { run.perfectStreak = 0 }
            if has("frenzy") && allPerfect && run.perfectStreak > 0 && run.perfectStreak % 3 == 0 { run.frenzyLeft = 3 }
        }

        let mimic = s.isChest && Double.random(in: 0..<1) < 0.25
        let span = s.weightKg.upperBound - s.weightKg.lowerBound
        let sizeFactor = span > 0 ? 0.8 + 0.6 * (reel.weightKg - s.weightKg.lowerBound) / span : 1
        var value = Double(s.baseValue) * sizeFactor * goldMultiplier * valueScale
        if allPerfect { value *= 1.5 }
        if s.isChest { value *= 1 + Double(run.casts) * 0.1 }
        let count = Double.random(in: 0..<1) < doubleCatchChance ? 2 : 1
        value *= Double(count)
        var gold = mimic ? 0 : max(1, Int(value.rounded()))
        if !mimic, petStars("seagull") > 0, Double.random(in: 0..<1) < 0.08 + 0.02 * Double(petStars("seagull")) {
            gold += max(5, gold / 2)
        }

        var pearls = 0
        if s.givesPearl && Double.random(in: 0..<1) < 0.5 { pearls += 1 }
        if s.rarity >= .epic && !s.isChest { pearls += 1; if has("lantern") { pearls += 1 } }
        if s.isBoss { pearls += 5 }
        let isNew = !s.isBoss && (dex[s.id]?.count ?? 0) == 0
        if isNew { pearls += 2 }

        do {
            var e = dex[s.id] ?? DexEntry()
            e.count += count
            e.bestKg = max(e.bestKg, reel.weightKg)
            dex[s.id] = e
        }

        self.gold += gold
        self.pearls += pearls
        totalCatches += count
        run.catches += count
        run.gold += gold
        run.pearls += pearls
        if s.isBoss { bossesCaught += 1 }

        let result = CatchResult(species: s, weightKg: reel.weightKg, gold: gold, pearls: pearls, count: count,
                                 perfect: allPerfect, auto: auto, isNew: isNew, mimic: mimic)
        lastCatch = result
        emit(.caught(result))
        resolveCast(bossCaught: s.isBoss)
    }

    private func escape(_ s: Species, weight: Double) {
        if has("ghostCatch") && !s.isBoss && Double.random(in: 0..<1) < 0.4 {
            land(makeReel(s), auto: true, valueScale: 0.5)
            return
        }
        run.perfectStreak = 0
        emit(.escaped(s))
        resolveCast(bossCaught: false)
    }

    private func resolveCast(bossCaught: Bool) {
        let wasBoss = bossIsNext
        run.casts += 1
        setPhase(.result(remaining: 1.4))

        if wasBoss {
            endRun(bossCaught: bossCaught)
            return
        }
        if Game.offerAt.contains(run.casts) && !run.offersTaken.contains(run.casts) {
            run.offersTaken.append(run.casts)
            if offer != nil, let first = offer?.randomElement() { run.augments.append(first.id) } // auto-pick stale offer
            offer = makeOffer()
            offerRerolled = false
            emit(.augmentOffered)
        }
        if bossIsNext {
            let boss = Catalog.bosses.randomElement()!
            run.bossSpecies = boss.id
        }
    }

    private func makeOffer() -> [Augment] {
        let available = Augments.all.filter { !run.augments.contains($0.id) }
        // Bias towards traits the player already invested in (TFT-style).
        var weighted: [Augment] = []
        for a in available {
            let bias = 1 + traitCount(a.trait)
            weighted += Array(repeating: a, count: bias)
        }
        var picks: [Augment] = []
        while picks.count < 3, !weighted.isEmpty {
            let a = weighted.randomElement()!
            picks.append(a)
            weighted.removeAll { $0 == a }
        }
        return picks
    }

    private func endRun(bossCaught: Bool) {
        let boss = run.bossSpecies.flatMap { Catalog.byID[$0] }?.name ?? "?"
        if !bossCaught { pearls += 2; run.pearls += 2 }
        let summary = RunSummary(number: run.number, catches: run.catches, gold: run.gold, pearls: run.pearls,
                                 bossCaught: bossCaught, bossName: boss, augments: run.augments)
        lastRun = summary
        runsCompleted += 1
        let next = run.number + 1
        run = RunState()
        run.number = next
        offer = nil
        emit(.runEnded(summary))
        save()
    }

    // MARK: Offline & daily

    /// Call on launch (after load) and when waking from sleep.
    func applyOffline(now: Date = Date()) {
        let elapsed = now.timeIntervalSince(lastSeen)
        lastSeen = now
        guard elapsed > 300 else { return }
        let hours = min(elapsed / 3600, offlineCapHours)
        let castsPerHour = 3600 / (waitTime + 5)
        let avgValue = 6.0 * goldMultiplier * (1 + luck)
        let fish = Int(castsPerHour * hours * 0.3)
        let g = Int(Double(fish) * avgValue)
        guard g > 0 else { return }
        gold += g
        totalCatches += fish
        offlineReport = OfflineReport(hours: hours, gold: g, fish: fish)
    }

    func applyDaily(now: Date = Date()) {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
        let today = f.string(from: now)
        if lastDaily != today { lastDaily = today; pearls += 5 }
    }

    // MARK: Persistence

    private struct Save: Codable {
        var gold: Int, pearls: Int
        var upgrades: [String: Int]
        var dex: [String: DexEntry]
        var owned: [String: Int]
        var equippedLure: String?, equippedPet: String?
        var pityEpic: Int, pityLegend: Int
        var totalCatches: Int, runsCompleted: Int, bossesCaught: Int
        var run: RunState
        var lastSeen: Date
        var lastDaily: String
    }

    static var saveURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("NotchFish", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("save.json")
    }

    func save() {
        lastSeen = Date()
        let s = Save(gold: gold, pearls: pearls,
                     upgrades: Dictionary(uniqueKeysWithValues: upgrades.map { ($0.key.rawValue, $0.value) }),
                     dex: dex, owned: owned, equippedLure: equippedLure, equippedPet: equippedPet,
                     pityEpic: pityEpic, pityLegend: pityLegend, totalCatches: totalCatches,
                     runsCompleted: runsCompleted, bossesCaught: bossesCaught, run: run,
                     lastSeen: lastSeen, lastDaily: lastDaily)
        if let data = try? JSONEncoder().encode(s) { try? data.write(to: Game.saveURL, options: .atomic) }
    }

    static func load() -> Game {
        let g = Game()
        if let data = try? Data(contentsOf: saveURL), let s = try? JSONDecoder().decode(Save.self, from: data) {
            g.gold = s.gold; g.pearls = s.pearls
            g.upgrades = Dictionary(uniqueKeysWithValues: s.upgrades.compactMap { k, v in UpgradeKind(rawValue: k).map { ($0, v) } })
            g.dex = s.dex; g.owned = s.owned; g.equippedLure = s.equippedLure; g.equippedPet = s.equippedPet
            g.pityEpic = s.pityEpic; g.pityLegend = s.pityLegend
            g.totalCatches = s.totalCatches; g.runsCompleted = s.runsCompleted; g.bossesCaught = s.bossesCaught
            g.run = s.run; g.lastSeen = s.lastSeen; g.lastDaily = s.lastDaily
        }
        return g
    }

    func reset() {
        let fresh = Game()
        gold = fresh.gold; pearls = fresh.pearls; upgrades = [:]; dex = [:]; owned = [:]
        equippedLure = nil; equippedPet = nil; pityEpic = 0; pityLegend = 0
        totalCatches = 0; runsCompleted = 0; bossesCaught = 0
        run = RunState(); offer = nil; lastCatch = nil; lastRun = nil
        setPhase(.waiting(remaining: 2, total: 2))
        save()
    }

    #if DEBUG
    func debugGrant() { gold += 5000; pearls += 200 }
    #endif
}
