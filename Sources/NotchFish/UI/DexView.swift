import SwiftUI

struct DexView: View {
    @ObservedObject var game: Game
    @State private var filter: Filter = .all
    @State private var rarity: Rarity?
    @State private var selected: Species?

    enum Filter: String, CaseIterable { case all = "All", caught = "Caught", missing = "Missing" }

    private let columns = [GridItem(.adaptive(minimum: 150, maximum: 200), spacing: 12)]

    private var species: [Species] {
        Catalog.dexSpecies.filter { s in
            let caught = (game.dex[s.id]?.count ?? 0) > 0
            switch filter {
            case .all: break
            case .caught: if !caught { return false }
            case .missing: if caught { return false }
            }
            if let rarity, s.rarity != rarity { return false }
            return true
        }
        .sorted { ($0.rarity.rawValue, $0.name) < ($1.rarity.rawValue, $1.name) }
    }

    var body: some View {
        ZStack {
            Theme.backdrop.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    PageHeader(title: "Fish-dex", subtitle: "Some fish only bite by day — others only at night.") {
                        CompletionRing(caught: game.dexCaughtCount, total: Catalog.dexSpecies.count)
                    }
                    HStack(spacing: 12) {
                        Picker("", selection: $filter) {
                            ForEach(Filter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 240)

                        Menu {
                            Button("All rarities") { rarity = nil }
                            Divider()
                            ForEach(Rarity.allCases, id: \.self) { r in Button(r.name) { rarity = r } }
                        } label: {
                            HStack(spacing: 6) {
                                Circle().fill(rarity?.color ?? Theme.secondary).frame(width: 7, height: 7)
                                Text(rarity?.name ?? "All rarities")
                            }
                            .font(Theme.label(12, .medium))
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                        Spacer()
                        Text("\(species.count) shown").font(Theme.label(11.5)).foregroundStyle(Theme.tertiary)
                    }
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(species) { s in
                            DexCard(species: s, entry: game.dex[s.id])
                                .onTapGesture { selected = s }
                        }
                    }
                    .animation(.easeInOut(duration: 0.2), value: species.map(\.id))
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 24)
            }
            .scrollIndicators(.never)
        }
        .sheet(item: $selected) { s in
            DexDetail(species: s, entry: game.dex[s.id]) { selected = nil }
        }
    }
}

private struct CompletionRing: View {
    let caught: Int
    let total: Int
    var body: some View {
        let p = total > 0 ? Double(caught) / Double(total) : 0
        HStack(spacing: 12) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.08), lineWidth: 5)
                Circle().trim(from: 0, to: p)
                    .stroke(AngularGradient(colors: [Theme.accent, Color(hex: 0xB79CFF), Theme.accent], center: .center),
                            style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(Int((p * 100).rounded()))%")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            }
            .frame(width: 50, height: 50)
            VStack(alignment: .leading, spacing: 1) {
                Text("\(caught) of \(total)").font(Theme.label(14, .bold)).foregroundStyle(.white)
                Text("species found").font(Theme.label(11)).foregroundStyle(Theme.secondary)
            }
        }
        .animation(.easeOut(duration: 0.6), value: caught)
    }
}

private struct DexCard: View {
    let species: Species
    let entry: DexEntry?

    var body: some View {
        let caught = (entry?.count ?? 0) > 0
        VStack(alignment: .leading, spacing: 9) {
            ZStack {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(RadialGradient(colors: [species.rarity.color.opacity(caught ? 0.22 : 0.06), Color.black.opacity(0.25)],
                                         center: .center, startRadius: 4, endRadius: 80))
                PixelFish(species: species, caught: caught, box: CGSize(width: 96, height: 50), maxScale: 6)
                    .opacity(caught ? 1 : 0.85)
                if !caught {
                    Image(systemName: "questionmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(Theme.tertiary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                        .padding(8)
                }
            }
            .frame(height: 74)

            VStack(alignment: .leading, spacing: 5) {
                Text(caught ? species.name : "???")
                    .font(Theme.label(13, .bold))
                    .foregroundStyle(caught ? .white : Theme.secondary)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    RarityChip(rarity: species.rarity, compact: true)
                    Spacer(minLength: 0)
                    if caught, let e = entry {
                        Text("×\(e.count)").font(Theme.label(11, .bold)).foregroundStyle(Theme.secondary).monospacedDigit()
                    } else {
                        TimeHint(time: species.time)
                    }
                }
                if caught, let e = entry {
                    Text("Best \(Fmt.kg(e.bestKg))")
                        .font(Theme.label(10.5, .medium))
                        .foregroundStyle(Theme.tertiary)
                } else {
                    Text(" ").font(Theme.label(10.5))
                }
            }
        }
        .padding(10)
        .card(radius: 14)
        .contentShape(Rectangle())
    }
}

struct TimeHint: View {
    let time: TimeWindow
    var body: some View {
        switch time {
        case .day: Label("Day", systemImage: "sun.max.fill").labelStyle(TightLabel())
            .font(Theme.label(10, .semibold)).foregroundStyle(Color(hex: 0xFFD166))
        case .night: Label("Night", systemImage: "moon.stars.fill").labelStyle(TightLabel())
            .font(Theme.label(10, .semibold)).foregroundStyle(Color(hex: 0xB79CFF))
        case .any: Label("Any time", systemImage: "clock").labelStyle(TightLabel())
            .font(Theme.label(10, .semibold)).foregroundStyle(Theme.tertiary)
        }
    }
}

private struct DexDetail: View {
    let species: Species
    let entry: DexEntry?
    let close: () -> Void

    var body: some View {
        let caught = (entry?.count ?? 0) > 0
        VStack(spacing: 18) {
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(RadialGradient(colors: [species.rarity.color.opacity(caught ? 0.3 : 0.08), Color(hex: 0x061018)],
                                         center: .center, startRadius: 10, endRadius: 200))
                PixelFish(species: species, caught: caught, box: CGSize(width: 220, height: 110), maxScale: 12)
            }
            .frame(height: 160)

            VStack(spacing: 6) {
                Text(caught ? species.name : "Unknown fish").font(Theme.title(22)).foregroundStyle(.white)
                HStack(spacing: 8) {
                    RarityChip(rarity: species.rarity)
                    TimeHint(time: species.time)
                }
                Text(caught ? species.flavor : hint)
                    .font(Theme.label(13, .regular))
                    .foregroundStyle(Theme.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.top, 4)
            }

            if caught, let e = entry {
                HStack(spacing: 0) {
                    detailStat("\(e.count)", "caught")
                    detailStat(Fmt.kg(e.bestKg), "best")
                    detailStat(e.firstCaught.map { $0.formatted(date: .abbreviated, time: .omitted) } ?? "—", "first caught")
                }
                .padding(.vertical, 12)
                .card(radius: 14, hoverable: false)
            }

            Button("Done", action: close)
                .keyboardShortcut(.defaultAction)
                .controlSize(.large)
        }
        .padding(24)
        .frame(width: 400)
        .background(Color(hex: 0x0B1A26))
        .preferredColorScheme(.dark)
    }

    private var hint: String {
        switch species.time {
        case .day: return "Not caught yet. This one only bites during the day."
        case .night: return "Not caught yet. This one only bites after dark (18:00–06:00)."
        case .any: return "Not caught yet. Keep fishing — and a little Luck helps."
        }
    }

    private func detailStat(_ v: String, _ l: String) -> some View {
        VStack(spacing: 2) {
            Text(v).font(Theme.label(15, .bold)).foregroundStyle(.white).monospacedDigit()
            Text(l).font(Theme.label(10.5)).foregroundStyle(Theme.tertiary)
        }
        .frame(maxWidth: .infinity)
    }
}
