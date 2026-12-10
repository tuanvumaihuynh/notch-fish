import SwiftUI

struct DexTab: View {
    @ObservedObject var game: Game

    private var caughtCount: Int { Catalog.dexSpecies.filter { (game.dex[$0.id]?.count ?? 0) > 0 }.count }

    var body: some View {
        let total = Catalog.dexSpecies.count
        let pct = total == 0 ? 0 : Double(caughtCount) / Double(total)
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                Text("Fish-dex").font(Theme.font(11, .semibold))
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.08))
                        Capsule().fill(LinearGradient(colors: [Rarity.uncommon.color, Rarity.rare.color], startPoint: .leading, endPoint: .trailing))
                            .frame(width: geo.size.width * pct)
                    }
                }
                .frame(width: 120, height: 4)
                Text("\(caughtCount)/\(total) · \(Int(pct * 100))%")
                    .font(Theme.mono(10, .semibold)).foregroundStyle(Theme.dim)
                Spacer()
                ForEach(Rarity.allCases, id: \.self) { r in
                    HStack(spacing: 2) {
                        Circle().fill(r.color).frame(width: 5, height: 5)
                        Text(r.name.prefix(1)).font(Theme.mono(8)).foregroundStyle(Theme.faint)
                    }
                }
            }
            ScrollView(.vertical, showsIndicators: false) {
                DexGrid(game: game).padding(.bottom, 2)
            }
        }
    }
}

struct DexGrid: View {
    @ObservedObject var game: Game
    static let columns = 6
    var body: some View {
        let rows = stride(from: 0, to: Catalog.dexSpecies.count, by: DexGrid.columns).map {
            Array(Catalog.dexSpecies[$0..<min($0 + DexGrid.columns, Catalog.dexSpecies.count)])
        }
        Grid(horizontalSpacing: 4, verticalSpacing: 4) {
            ForEach(rows.indices, id: \.self) { r in
                GridRow {
                    ForEach(0..<DexGrid.columns, id: \.self) { c in
                        if c < rows[r].count {
                            DexCell(species: rows[r][c], entry: game.dex[rows[r][c].id])
                        } else {
                            Color.clear.frame(height: 30)
                        }
                    }
                }
            }
        }
    }
}

private struct DexCell: View {
    let species: Species
    let entry: DexEntry?
    @State private var hover = false

    var body: some View {
        let caught = (entry?.count ?? 0) > 0
        let rc = species.rarity.color
        HStack(spacing: 4) {
            FishGlyph(shape: species.shape, color: Color(hex: species.color), accent: Color(hex: species.accent), silhouette: !caught)
                .frame(width: 26, height: 20)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 3) {
                    Circle().fill(rc).frame(width: 4, height: 4)
                    Text(caught ? species.name : "???")
                        .font(Theme.font(9, .semibold))
                        .foregroundStyle(caught ? .white : Theme.faint)
                        .lineLimit(1).minimumScaleFactor(0.75)
                }
                if let e = entry, caught {
                    Text("×\(e.count) · \(fmtKg(e.bestKg))")
                        .font(Theme.mono(7.5))
                        .foregroundStyle(Theme.dim)
                        .lineLimit(1).minimumScaleFactor(0.7)
                } else {
                    Text(hint)
                        .font(Theme.mono(7.5))
                        .foregroundStyle(Theme.faint)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4).padding(.vertical, 3)
        .frame(height: 30)
        .background(RoundedRectangle(cornerRadius: 6).fill(caught ? rc.opacity(hover ? 0.16 : 0.08) : Color.white.opacity(0.03)))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(caught ? rc.opacity(0.35) : Theme.stroke, lineWidth: 1))
        .onHover { hover = $0 }
        .help(caught ? "\(species.name) — \(species.rarity.name)\n\(species.flavor)" : "\(species.rarity.name) · \(hint)")
    }

    private var hint: String {
        switch species.time {
        case .night: return "🌙 night"
        case .day: return "☀️ day"
        case .any: return species.isChest ? "🪙 treasure" : "anytime"
        }
    }
}
