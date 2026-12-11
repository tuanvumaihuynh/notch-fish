import Foundation

/// FAN PACK — non-commercial parody fan art of third-party characters (Doraemon © Fujiko Pro / Shogakukan;
/// "Italian brainrot" meme characters belong to their respective creators). NotchFish is free & open source.
/// Everything fan-made lives in this file + Scene/Skins/FanSkinGrids.swift, so it can be removed in one step
/// (delete both files and set `enabled = false`) if a rights holder asks.
enum FanPack {
    static let enabled = true

    static let skins: [Skin] = [
        .init(id: "fan_nobita", name: "Nobita (0 điểm)", tagline: "Uses his zero-point test as bait. Still crying.", price: 12_000, tier: .uncommon,
              artNotes: "Troll parody of Nobita: round glasses, yellow shirt, blue shorts, black hair. Tears streaming (blue pixels) while fishing; a test paper with a big red '0' hangs on the hook as bait. Idle: sniffling shoulders. Fidgets: wipes tears with sleeve, falls asleep instantly (zzz) then jolts, looks at the 0 paper and sobs harder."),
        .init(id: "fan_suneo", name: "Suneo Flexing", tagline: "His rod is imported. He'll tell you twice.", price: 30_000, tier: .rare,
              artNotes: "Troll parody of Suneo: spiky swept hair, pointy face, smug grin, green shirt. Holds a golden rod, nose up. Fidgets: shows off a shiny gadget/phone to nobody, smug laugh (mouth wide, eyes closed), polishes the golden rod."),
        .init(id: "fan_chaien", name: "Chaien Concert", tagline: "Sings to the fish. The fish leave.", price: 70_000, tier: .epic,
              artNotes: "Troll parody of Chaien/Gian: big stocky kid, orange shirt, angry eyebrows, wide mouth. Fishing with one hand, a microphone in the other, singing (music notes that look crooked/jagged). Fidgets: belts a loud note (mouth huge, notes burst), shakes fist, 'MINE' grab pose."),
        .init(id: "fan_tungtung", name: "Tung Tung Tung Sahur", tagline: "Tung. Tung. Tung. Fish.", price: 45_000, tier: .rare,
              artNotes: "Brainrot parody: a living wooden log/bat creature with blank wide eyes and tiny smile, holding a baseball bat; fishes with the bat. Fidgets: knocks the bat 3 times (tung tung tung), stares menacingly, bounces."),
        .init(id: "fan_tralalero", name: "Tralalero Tralala", tagline: "A shark in Nikes. Fishing for its cousins.", price: 85_000, tier: .epic,
              artNotes: "Brainrot parody: blue shark standing on legs wearing blue sneakers, toothy grin. Fidgets: dances on sneakers, chomps at the line, fin wave."),
        .init(id: "fan_ballerina", name: "Ballerina Cappuccina", tagline: "Pirouettes between bites. Smells like espresso.", price: 120_000, tier: .epic,
              artNotes: "Brainrot parody: a cappuccino cup as a head (foam on top, cup handle) on a ballerina body with a pink tutu. Fidgets: pirouette (2–3 frames rotation), foam steam puff, curtsy."),
        .init(id: "fan_bombardiro", name: "Bombardiro Crocodilo", tagline: "Half crocodile, half bomber. All fisherman.", price: 200_000, tier: .legendary,
              artNotes: "Brainrot parody: green crocodile head on a small military bomber plane body hovering over the dock, propeller spinning. Fishes by dropping the line from the plane. Fidgets: propeller blur, drops a tiny bomb that is actually bait, jaw snap."),
        .init(id: "fan_patapim", name: "Brr Brr Patapim", tagline: "A tree. With feet. With a fishing rod.", price: 160_000, tier: .legendary,
              artNotes: "Brainrot parody: little forest-tree creature with a monkey-ish face peeking from leaves, huge bare feet, holding the rod in a branch. Fidgets: wiggles big toes, leaves rustle, 'brr brr' shiver."),
        .init(id: "fan_doraemon", name: "Doraemon Gigachad", tagline: "Pulls a bigger rod from his pocket. Then flexes.", price: 1_000_000, tier: .mythic,
              artNotes: "THE premium troll showpiece. Parody of Doraemon as a gigachad: blue robot cat head with white face and red nose, gold bell on red collar, but on an absurdly MUSCULAR body (huge chest/arms, blue skin, white belly with the 4D pocket), square chiseled jaw with stubble shading, half-lidded confident eyes, sunglasses optional. Holds the rod with one finger. Idle: pecs bounce, bell jingles (glint). Fidgets: pulls an oversized golden rod / dorayaki out of the pocket, double-bicep flex, confident nod with jaw sparkle, eats a dorayaki in one bite."),
    ]
}
