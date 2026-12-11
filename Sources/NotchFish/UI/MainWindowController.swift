import AppKit
import SwiftUI

/// Selection state shared between the controller and the SwiftUI tree.
final class WindowState: ObservableObject {
    @Published var section: MainSection = .aquarium
    /// Window is open (not closed). While false the SwiftUI tree is torn down so nothing observes
    /// the game or animates in the background.
    @Published var open = false
    /// Window is on screen, not minimized or fully occluded → run decorative animations.
    @Published var live = false
}

/// Hosting root: builds the real UI only while the window is open.
struct MainRoot: View {
    let game: Game
    @ObservedObject var state: WindowState

    var body: some View {
        if state.open {
            MainView(game: game, state: state)
                .environment(\.animationsLive, state.live)
        } else {
            Color(hex: 0x060F17)
        }
    }
}

/// The main NotchFish window (Aquarium / Music / Wardrobe / Tackle Shop / Fish-dex / Settings).
/// Created lazily; closing only hides it.
final class MainWindowController: NSObject, NSWindowDelegate {
    static let shared = MainWindowController()
    var game: Game!

    let state = WindowState()
    private var window: NSWindow?

    func show(_ section: MainSection = .aquarium) {
        guard game != nil else { return }
        if window == nil { build() }
        state.section = section
        state.open = true
        state.live = true
        // Show a Dock icon while the main window is open (app is .accessory otherwise).
        if NSApp.activationPolicy() != .regular { NSApp.setActivationPolicy(.regular) }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
        AquariumStage.shared?.setVisible(true)
    }

    var isVisible: Bool { window?.isVisible ?? false }

    private func build() {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 960, height: 640),
                         styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                         backing: .buffered, defer: false)
        w.title = "NotchFish"
        w.titleVisibility = .hidden
        w.titlebarAppearsTransparent = true
        w.toolbarStyle = .unified
        w.toolbar = NSToolbar(identifier: "NotchFishMain")
        w.isReleasedWhenClosed = false
        w.minSize = NSSize(width: 820, height: 560)
        w.appearance = NSAppearance(named: .darkAqua)
        w.backgroundColor = NSColor(srgbRed: 0.03, green: 0.07, blue: 0.10, alpha: 1)
        w.collectionBehavior = [.fullScreenPrimary]

        let host = NSHostingController(rootView: MainRoot(game: game, state: state))
        host.sizingOptions = []
        w.contentViewController = host
        w.setContentSize(NSSize(width: 960, height: 640))
        w.center()
        w.setFrameAutosaveName("NotchFishMainWindow")
        w.delegate = self
        window = w

        NotificationCenter.default.addObserver(self, selector: #selector(occlusionChanged),
                                               name: NSWindow.didChangeOcclusionStateNotification, object: w)
    }

    @objc private func occlusionChanged(_ n: Notification) {
        guard let w = window else { return }
        let live = w.isVisible && w.occlusionState.contains(.visible) && !w.isMiniaturized
        AquariumStage.shared?.setVisible(live)
        if state.live != live { state.live = live }
    }

    func windowWillClose(_ notification: Notification) {
        AquariumStage.shared?.setVisible(false)
        state.live = false
        // Tear the SwiftUI tree down after the close animation so nothing keeps updating offscreen.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            guard let self, !(self.window?.isVisible ?? false) else { return }
            self.state.open = false
        }
        // Back to a menu-bar-only app: drop the Dock icon once the window is gone.
        DispatchQueue.main.async {
            if !YouTubeLibraryController.shared.isVisible { NSApp.setActivationPolicy(.accessory) }
        }
    }
    func windowDidMiniaturize(_ notification: Notification) { AquariumStage.shared?.setVisible(false); state.live = false }
    func windowDidDeminiaturize(_ notification: Notification) { AquariumStage.shared?.setVisible(true); state.live = true }
}

// MARK: - Root view

struct MainView: View {
    @ObservedObject var game: Game
    @ObservedObject var state: WindowState

    var body: some View {
        HStack(spacing: 0) {
            Sidebar(game: game, state: state)
                .frame(width: 214)
            ZStack {
                switch state.section {
                case .aquarium: AquariumView(game: game)
                case .shop: ShopView(game: game)
                case .dex: DexView(game: game)
                case .settings: SettingsView(game: game)
                case .music: MusicView()
                case .wardrobe: WardrobeView(game: game)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .transition(.opacity)
            .animation(.easeInOut(duration: 0.18), value: state.section)
        }
        .background(Color(hex: 0x060F17))
        .tint(Theme.accent)
        .preferredColorScheme(.dark)
    }
}

struct Sidebar: View {
    @ObservedObject var game: Game
    @ObservedObject var state: WindowState
    @ObservedObject private var settings = AppSettings.shared
    // Easter egg: 5 quick taps on the logo → +50k gold.
    @State private var taps: [Date] = []
    @State private var logoPop = false
    @State private var showBonus = false

    private func logoTapped() {
        let now = Date()
        taps = taps.filter { now.timeIntervalSince($0) < 2 } + [now]
        withAnimation(.spring(response: 0.18, dampingFraction: 0.5)) { logoPop = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.6)) { logoPop = false }
        }
        guard taps.count >= 5 else { return }
        taps = []
        game.gold += 50_000
        Sound.shared.play(.coin)
        withAnimation(.easeOut(duration: 0.25)) { showBonus = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            withAnimation(.easeIn(duration: 0.3)) { showBonus = false }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Brand (sits below the traffic lights).
            HStack(spacing: 10) {
                Image(systemName: "fish.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: 30, height: 30)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(LinearGradient(colors: [Color(hex: 0x7BE7F5), Theme.accent], startPoint: .top, endPoint: .bottom)))
                    .shadow(color: Theme.accent.opacity(0.35), radius: 8, y: 2)
                    .scaleEffect(logoPop ? 1.25 : 1)
                    .overlay(alignment: .top) {
                        if showBonus {
                            Text("+50k")
                                .font(.system(size: 11, weight: .heavy, design: .rounded))
                                .foregroundStyle(Color(hex: 0xFFD166))
                                .fixedSize()
                                .offset(y: -18)
                                .transition(.move(edge: .bottom).combined(with: .opacity))
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { logoTapped() }
                VStack(alignment: .leading, spacing: 1) {
                    Text("NotchFish").font(.system(size: 14, weight: .bold, design: .rounded)).foregroundStyle(.white)
                    HStack(spacing: 5) {
                        Circle().fill(game.isPaused ? Color.orange : Color(hex: 0x5BD46A)).frame(width: 6, height: 6)
                        Text(game.isPaused ? (game.cameraPaused ? "Paused · on a call" : "Paused") : "Fishing")
                            .font(Theme.label(10.5, .medium)).foregroundStyle(Theme.secondary)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 58)
            .padding(.bottom, 22)

            VStack(spacing: 3) {
                ForEach(MainSection.allCases) { s in
                    NavItem(section: s, selected: state.section == s,
                            playing: s == .music && MusicControl.isOn) {
                        withAnimation(.easeInOut(duration: 0.18)) { state.section = s }
                    }
                }
            }
            .padding(.horizontal, 10)

            Spacer()

            VStack(alignment: .leading, spacing: 10) {
                Text("BALANCE")
                    .font(.system(size: 9.5, weight: .heavy, design: .rounded))
                    .tracking(1.1)
                    .foregroundStyle(Theme.tertiary)
                HStack(spacing: 8) {
                    Coin(size: 16)
                    Text(Fmt.gold(game.gold))
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .foregroundStyle(.white)
                        .animation(.snappy, value: game.gold)
                }
                HStack(spacing: 4) {
                    Image(systemName: "fish").font(.system(size: 10, weight: .semibold))
                    Text("\(game.today.catches) caught today")
                }
                .font(Theme.label(11, .medium))
                .foregroundStyle(Theme.secondary)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(radius: 14, hoverable: false)
            .padding(12)
        }
        .frame(maxHeight: .infinity)
        .background(
            LinearGradient(colors: [Color(hex: 0x0D1D2A), Color(hex: 0x09151F)], startPoint: .top, endPoint: .bottom)
        )
        .overlay(alignment: .trailing) { Rectangle().fill(Color.white.opacity(0.06)).frame(width: 0.6) }
        .ignoresSafeArea()
    }
}

private struct NavItem: View {
    let section: MainSection
    let selected: Bool
    var playing = false
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 11) {
                Image(systemName: section.symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(selected ? Theme.accent : Theme.secondary)
                    .frame(width: 20)
                Text(section.title)
                    .font(Theme.label(13, selected ? .semibold : .medium))
                    .foregroundStyle(selected ? .white : Color.white.opacity(0.78))
                Spacer()
                if playing {
                    EQBars(color: Theme.accent, count: 3, maxHeight: 10, barWidth: 2)
                        .transition(.opacity.combined(with: .scale(scale: 0.8)))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(selected ? Theme.accent.opacity(0.15) : (hovering ? Color.white.opacity(0.05) : .clear))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(selected ? Theme.accent.opacity(0.25) : .clear, lineWidth: 0.6)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(.easeOut(duration: 0.12)) { hovering = h } }
    }
}
