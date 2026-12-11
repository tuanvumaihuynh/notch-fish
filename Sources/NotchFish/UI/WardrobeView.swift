import SwiftUI

/// Caches skin preview frames, pre-upscaled with nearest-neighbour so they stay crisp no matter how
/// SwiftUI resamples them. Each image keeps its NATIVE pixel size as `size` (points).
/// Skins with bundled art (Resources/Skins/<id>/*.png, 64px) use those frames; others fall back to SkinArt.
enum SkinPreviewCache {
    static let artFrameNames = ["idle", "idle_b", "pull", "fidget"]
    private static var cache: [String: [NSImage]] = [:]
    private static var splashCache: [String: NSImage?] = [:]

    static func isArt(_ id: String) -> Bool { Assets.hasArt(id) }

    static func frames(_ id: String) -> [NSImage] {
        if let f = cache[id] { return f }
        let f: [NSImage]
        if isArt(id) {
            f = artFrameNames.compactMap { Assets.skinFrame(id, $0) }.map { crisp($0, upscale: 4) }
        } else {
            f = SkinArt.previewFrames(id).map { crisp($0, upscale: 16) }
        }
        cache[id] = f
        return f
    }

    static func splash(_ id: String) -> NSImage? {
        if let s = splashCache[id] { return s }
        let s = Assets.splash(id)
        splashCache[id] = s
        return s
    }

    private static func crisp(_ img: NSImage, upscale: Int) -> NSImage {
        guard let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return img }
        let w = cg.width * upscale, h = cg.height * upscale
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return img }
        ctx.interpolationQuality = .none
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let big = ctx.makeImage() else { return img }
        return NSImage(cgImage: big, size: NSSize(width: cg.width, height: cg.height))
    }
}

/// Skin shop: an animated matrix of fishers. Cosmetic only.
struct WardrobeView: View {
    @ObservedObject var game: Game
    @State private var detail: Skin?

    var body: some View {
        ZStack {
            Theme.backdrop.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    PageHeader(title: "Wardrobe", subtitle: "Dress up your fisher. Purely cosmetic, purely ridiculous.") {
                        GoldPill(amount: game.gold, big: true)
                    }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 196, maximum: 260), spacing: 16)], spacing: 16) {
                        ForEach(Skins.all) { skin in
                            SkinCard(game: game, skin: skin) { detail = skin }
                        }
                    }
                    Text("\(game.ownedSkins.count)/\(Skins.all.count) collected · Skins change how your fisher looks in the notch.")
                        .font(Theme.label(11, .regular))
                        .foregroundStyle(Theme.tertiary)
                        .padding(.leading, 4)
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 24)
            }
            .scrollIndicators(.never)
        }
        .sheet(item: $detail) { skin in
            SkinDetail(game: game, skin: skin) { detail = nil }
        }
    }
}

// MARK: - Animated sprite

/// Cycles a skin's preview frames with crisp integer scaling: ~6fps for pixel-grid skins,
/// ~3fps (idle → idle_b → pull → fidget) for 64px art skins, drawn at `artScale`.
struct SkinSprite: View {
    let skinID: String
    var scale: CGFloat = 8
    var artScale: CGFloat = 2
    var fps: Double = 6
    var paused = false
    @Environment(\.animationsLive) private var live

    var body: some View {
        let frames = SkinPreviewCache.frames(skinID)
        let art = SkinPreviewCache.isArt(skinID)
        let scale = art ? artScale : self.scale
        let fps = art ? 3 : self.fps
        TimelineView(.animation(minimumInterval: 1 / fps, paused: paused || !live)) { ctx in
            let i = frames.isEmpty ? 0 : (paused ? 0 : Int(ctx.date.timeIntervalSinceReferenceDate * fps) % frames.count)
            if let img = frames.isEmpty ? nil : frames[i] {
                Image(nsImage: img)
                    .interpolation(.none)
                    .resizable()
                    .frame(width: img.size.width * scale, height: img.size.height * scale)
            }
        }
    }
}

/// Little night-pond diorama behind the sprite: sky, water band, dock planks.
struct PondBackdrop: View {
    var tier: Rarity
    var showDock = true   // art skins have their own dock baked in
    var body: some View {
        GeometryReader { g in
            let h = g.size.height
            ZStack(alignment: .bottom) {
                LinearGradient(colors: [Color(hex: 0x15283D), Color(hex: 0x0B1826)], startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [tier.color.opacity(0.22), .clear], center: .init(x: 0.5, y: 0.45),
                               startRadius: 4, endRadius: h * 0.7)
                // Water
                LinearGradient(colors: [Color(hex: 0x1D4E6E), Color(hex: 0x0E2A3E)], startPoint: .top, endPoint: .bottom)
                    .frame(height: h * 0.26)
                    .overlay(alignment: .top) { Rectangle().fill(Color.white.opacity(0.18)).frame(height: 1) }
                // Dock
                if showDock {
                HStack(spacing: 2) {
                    ForEach(0..<5, id: \.self) { _ in Rectangle().fill(Color(hex: 0x6B4A2F)) }
                }
                .frame(width: g.size.width * 0.5, height: 6)
                .overlay(alignment: .bottom) {
                    HStack {
                        Rectangle().fill(Color(hex: 0x4A3220)).frame(width: 4, height: h * 0.18)
                        Spacer()
                        Rectangle().fill(Color(hex: 0x4A3220)).frame(width: 4, height: h * 0.18)
                    }
                    .padding(.horizontal, 10)
                    .offset(y: h * 0.18)
                }
                .padding(.bottom, h * 0.26 - 2)
                }
            }
        }
    }
}

// MARK: - Card

private struct SkinCard: View {
    @ObservedObject var game: Game
    let skin: Skin
    let onOpen: () -> Void
    @State private var hovering = false
    @State private var bounce = false
    @State private var sparkle = 0

    private var owned: Bool { game.owns(skin) }
    private var equipped: Bool { game.equippedSkin == skin.id }
    private var mythic: Bool { skin.tier == .mythic }
    private var art: Bool { SkinPreviewCache.isArt(skin.id) }

    var body: some View {
        VStack(spacing: 0) {
            // Preview
            ZStack(alignment: .bottom) {
                PondBackdrop(tier: skin.tier, showDock: !art)
                SkinSprite(skinID: skin.id, scale: 8, artScale: 2)
                    .padding(.bottom, art ? 18 : 30)
                    .scaleEffect(bounce ? 1.12 : 1, anchor: .bottom)
                SparkleBurst(trigger: sparkle, color: skin.tier.color)
                    .padding(.bottom, 60)
            }
            .frame(height: 168)
            .clipped()
            .overlay(alignment: .topLeading) {
                RarityChip(rarity: skin.tier, compact: true).padding(10)
            }
            .overlay(alignment: .topTrailing) {
                if equipped {
                    Label("Wearing", systemImage: "checkmark")
                        .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 7).padding(.vertical, 3)
                        .background(Capsule().fill(Theme.accent))
                        .padding(10)
                }
            }

            // Info
            VStack(alignment: .leading, spacing: 4) {
                Text(skin.name)
                    .font(Theme.label(14.5, .bold))
                    .foregroundStyle(mythic ? AnyShapeStyle(MythicGradient.text) : AnyShapeStyle(Color.white))
                Text(skin.tagline)
                    .font(Theme.label(11, .regular))
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(2, reservesSpace: true)
                actionRow.padding(.top, 6)
            }
            .padding(12)
        }
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(hovering ? Theme.cardHover : Theme.card))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(border)
        .shadow(color: skin.tier.color.opacity(glowOpacity), radius: hovering ? 18 : 10, y: 4)
        .scaleEffect(hovering ? 1.015 : 1)
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .onTapGesture(perform: onOpen)
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hovering = h } }
    }

    private var glowOpacity: Double {
        switch skin.tier {
        case .mythic: return hovering ? 0.55 : 0.35
        case .legendary: return hovering ? 0.4 : 0.22
        case .epic: return hovering ? 0.3 : 0.14
        default: return hovering ? 0.15 : 0
        }
    }

    @ViewBuilder private var border: some View {
        if mythic {
            MythicBorder(radius: 18, width: 2)
        } else {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(skin.tier >= .rare ? skin.tier.color.opacity(equipped ? 0.8 : 0.4) : (equipped ? Theme.accent.opacity(0.7) : Theme.stroke),
                              lineWidth: equipped || skin.tier >= .rare ? 1.2 : 0.6)
        }
    }

    @ViewBuilder private var actionRow: some View {
        HStack {
            if equipped {
                Label("Equipped", systemImage: "checkmark.circle.fill")
                    .font(Theme.label(12, .semibold))
                    .foregroundStyle(Theme.accent)
                Spacer()
            } else if owned {
                Text("Owned").font(Theme.label(11.5, .medium)).foregroundStyle(Theme.tertiary)
                Spacer()
                Button("Equip") {
                    withAnimation(.snappy) { game.equip(skin) }
                    CharacterAudio.shared.play(.equip, skin: skin.id)
                    celebrate()
                }
                .buttonStyle(PillButtonStyle(fill: Theme.accent))
            } else {
                PriceTag(price: skin.price, affordable: game.canBuy(skin), shortfall: max(0, skin.price - game.gold))
                Spacer()
                Button("Buy") {
                    withAnimation(.snappy) { game.buy(skin) }
                    if game.owns(skin) { CharacterAudio.shared.play(.equip, skin: skin.id) }
                    celebrate()
                }
                .buttonStyle(PillButtonStyle(fill: Theme.gold))
                .disabled(!game.canBuy(skin))
            }
        }
        .frame(height: 28)
    }

    private func celebrate() {
        sparkle += 1
        withAnimation(.spring(response: 0.22, dampingFraction: 0.45)) { bounce = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { bounce = false }
        }
    }
}

struct PriceTag: View {
    let price: Int
    let affordable: Bool
    var shortfall: Int = 0
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 5) {
                if price == 0 {
                    Text("Free").font(Theme.label(13, .bold)).foregroundStyle(.white)
                } else {
                    Coin(size: 12)
                    Text(Fmt.gold(price))
                        .font(.system(size: 13.5, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(affordable ? .white : Theme.secondary)
                }
            }
            if !affordable && shortfall > 0 {
                Text("need \(Fmt.gold(shortfall)) more")
                    .font(Theme.label(9.5, .medium))
                    .foregroundStyle(Theme.tertiary)
            }
        }
    }
}

struct PillButtonStyle: ButtonStyle {
    var fill: Color
    func makeBody(configuration: Configuration) -> some View {
        PillBody(configuration: configuration, fill: fill)
    }
    private struct PillBody: View {
        let configuration: Configuration
        let fill: Color
        @Environment(\.isEnabled) private var enabled
        var body: some View {
            configuration.label
                .font(Theme.label(12, .bold))
                .foregroundStyle(enabled ? Theme.ink : Color.white.opacity(0.35))
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(Capsule().fill(enabled ? fill : Color.white.opacity(0.07)))
                .scaleEffect(configuration.isPressed ? 0.94 : 1)
                .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
        }
    }
}

// MARK: - Mythic flair

enum MythicGradient {
    static let colors: [Color] = [Color(hex: 0xFF4F9A), Color(hex: 0xFFB627), Color(hex: 0x5BD46A),
                                  Color(hex: 0x4DA3FF), Color(hex: 0xB46BFF), Color(hex: 0xFF4F9A)]
    static var text: LinearGradient {
        LinearGradient(colors: [Color(hex: 0xFFD166), Color(hex: 0xFF4F9A), Color(hex: 0xB46BFF)],
                       startPoint: .leading, endPoint: .trailing)
    }
}

/// Slowly rotating rainbow border with a soft glow — reserved for the mythic Chad Angler.
struct MythicBorder: View {
    var radius: CGFloat
    var width: CGFloat = 2
    @Environment(\.animationsLive) private var live
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !live)) { ctx in
            let angle = Angle.degrees(ctx.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 6) / 6 * 360)
            let gradient = AngularGradient(colors: MythicGradient.colors, center: .center, angle: angle)
            ZStack {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(gradient, lineWidth: width)
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(gradient, lineWidth: width * 3)
                    .blur(radius: 6)
                    .opacity(0.5)
            }
        }
        .allowsHitTesting(false)
    }
}

/// Little radial burst of dots, replayed whenever `trigger` changes.
struct SparkleBurst: View {
    let trigger: Int
    var color: Color
    @State private var progress: CGFloat = 1

    var body: some View {
        ZStack {
            ForEach(0..<12, id: \.self) { i in
                let a = Double(i) / 12 * 2 * .pi
                Circle()
                    .fill(i.isMultiple(of: 2) ? Theme.gold : color)
                    .frame(width: 5, height: 5)
                    .offset(x: CGFloat(cos(a)) * 54 * progress, y: CGFloat(sin(a)) * 40 * progress)
                    .opacity(Double(1 - progress))
                    .scaleEffect(1.2 - progress * 0.6)
            }
        }
        .allowsHitTesting(false)
        .onChange(of: trigger) { _, _ in
            progress = 0
            withAnimation(.easeOut(duration: 0.7)) { progress = 1 }
        }
    }
}

// MARK: - Detail sheet

private struct SkinDetail: View {
    @ObservedObject var game: Game
    let skin: Skin
    let close: () -> Void
    @State private var sparkle = 0

    private var frames: [NSImage] { SkinPreviewCache.frames(skin.id) }
    private var art: Bool { SkinPreviewCache.isArt(skin.id) }

    /// After equipping, let the sparkle play for a beat, then dismiss the sheet.
    private func closeSoon() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { close() }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    RarityChip(rarity: skin.tier)
                    Text(skin.name)
                        .font(Theme.title(26))
                        .foregroundStyle(skin.tier == .mythic ? AnyShapeStyle(MythicGradient.text) : AnyShapeStyle(Color.white))
                    Text(skin.tagline).font(Theme.label(13, .regular)).foregroundStyle(Theme.secondary)
                }
                Spacer()
                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.secondary)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(Color.white.opacity(0.08)))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
                .zIndex(1)
            }

            ZStack(alignment: .bottom) {
                if let splash = SkinPreviewCache.splash(skin.id) {
                    PondBackdrop(tier: skin.tier, showDock: false)
                        .allowsHitTesting(false)
                    // Fit (not fill): a filled square splash overflowed the 290pt frame, and the
                    // overflow still swallowed clicks — including the close button above it.
                    Image(nsImage: splash)
                        .interpolation(.none)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .padding(.top, 10)
                        .frame(maxWidth: .infinity, maxHeight: 290)
                        .allowsHitTesting(false)
                    // Live sprite in the corner so the splash still shows what you'll see in the notch.
                    SkinSprite(skinID: skin.id, scale: 6, artScale: 1.5)
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.black.opacity(0.35)))
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                } else {
                    PondBackdrop(tier: skin.tier, showDock: !art)
                    SkinSprite(skinID: skin.id, scale: 14, artScale: 3.5)
                        .padding(.bottom, art ? 34 : 46)
                }
                SparkleBurst(trigger: sparkle, color: skin.tier.color).padding(.bottom, 110)
            }
            .frame(height: 290)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                if skin.tier == .mythic { MythicBorder(radius: 16, width: 2) }
                else { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(skin.tier.color.opacity(0.35), lineWidth: 1) }
            }

            // Frame matrix: every animation frame side by side.
            VStack(alignment: .leading, spacing: 8) {
                Text("ALL FRAMES · \(frames.count)")
                    .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                    .tracking(1.1)
                    .foregroundStyle(Theme.tertiary)
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(Array(frames.enumerated()), id: \.offset) { _, img in
                            Image(nsImage: img)
                                .interpolation(.none)
                                .resizable()
                                .frame(width: img.size.width * (art ? 1.25 : 4), height: img.size.height * (art ? 1.25 : 4))
                                .padding(6)
                                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(0.05)))
                        }
                    }
                }
                .scrollIndicators(.never)
            }

            HStack(spacing: 10) {
                Button {
                    CharacterAudio.shared.play(.bigCatch, skin: skin.id)
                    sparkle += 1
                } label: {
                    Text("▶︎ Preview Big Catch")
                }
                .buttonStyle(PillButtonStyle(fill: Color.white.opacity(0.85)))
                .help("Hear this fisher's Big Catch celebration")
                if game.equippedSkin == skin.id {
                    Label("Equipped", systemImage: "checkmark.circle.fill")
                        .font(Theme.label(13, .semibold)).foregroundStyle(Theme.accent)
                    Spacer()
                } else if game.owns(skin) {
                    Text("You own this skin.").font(Theme.label(12, .medium)).foregroundStyle(Theme.secondary)
                    Spacer()
                    Button("Equip") {
                        withAnimation(.snappy) { game.equip(skin) }
                        CharacterAudio.shared.play(.equip, skin: skin.id)
                        sparkle += 1
                        closeSoon()
                    }
                        .buttonStyle(PillButtonStyle(fill: Theme.accent))
                } else {
                    PriceTag(price: skin.price, affordable: game.canBuy(skin), shortfall: max(0, skin.price - game.gold))
                    Spacer()
                    Button("Buy & Equip") {
                        withAnimation(.snappy) { game.buy(skin) }
                        sparkle += 1
                        if game.owns(skin) {
                            CharacterAudio.shared.play(.equip, skin: skin.id)
                            closeSoon()
                        }
                    }
                        .buttonStyle(PillButtonStyle(fill: Theme.gold))
                        .disabled(!game.canBuy(skin))
                }
            }
        }
        .padding(24)
        .frame(width: 520)
        .background(LinearGradient(colors: [Color(hex: 0x10222F), Color(hex: 0x09151F)], startPoint: .top, endPoint: .bottom))
        .preferredColorScheme(.dark)
    }
}
