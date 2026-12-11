import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @ObservedObject var game: Game
    @ObservedObject private var settings = AppSettings.shared
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?
    @State private var confirmReset = false
    @State private var autoUpdate = Updates.shared.automaticallyChecks

    private var updateSubtitle: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        if let d = Updates.shared.lastChecked {
            return "Version \(v) · last checked \(d.formatted(.relative(presentation: .named)))"
        }
        return "Version \(v)"
    }

    var body: some View {
        ZStack {
            Theme.backdrop.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    PageHeader(title: "Settings", subtitle: "Quiet by default. Tune it to your workday.") { EmptyView() }

                    group("Fishing") {
                        row("Show fisher in the notch", "The little strip next to your notch.", symbol: "rectangle.topthird.inset.filled") {
                            Toggle("", isOn: $settings.showStrip)
                        }
                        separator
                        row("Display", "Which screen the strip lives on. Screens without a notch get a floating island.",
                            symbol: "display") {
                            Picker("", selection: $settings.displayChoice) {
                                ForEach(DisplayPicker.options(), id: \.0) { opt in Text(opt.1).tag(opt.0) }
                            }
                            .labelsHidden()
                            .frame(maxWidth: 220)
                        }
                        separator
                        row("Pause during calls", "Stops fishing while your camera is in use.", symbol: "video.slash.fill") {
                            Toggle("", isOn: $settings.pauseOnCamera)
                        }
                        separator
                        row("Pause fishing", game.isPaused ? "The fisher is taking a break." : "The fisher is out on the water.",
                            symbol: "pause.circle.fill") {
                            Toggle("", isOn: Binding(get: { game.userPaused }, set: { game.userPaused = $0 }))
                        }
                    }

                    group("Sound") {
                        row("Sound effects", "Soft splashes and chimes on catches.", symbol: "speaker.wave.2.fill") {
                            Toggle("", isOn: $settings.soundOn)
                        }
                        separator
                        row("Effects volume", "\(Int(settings.sfxVolume * 100))%", symbol: "slider.horizontal.3") {
                            Slider(value: $settings.sfxVolume, in: 0...1) { editing in
                                if !editing { AudioHooks.previewSFX?() }
                            }
                            .frame(width: 180)
                            .disabled(!settings.soundOn)
                        }
                        separator
                        row("Music", MusicControl.isOn ? "Playing \(settings.ambienceStyle.title)." : "Paused.", symbol: "music.note") {
                            HStack(spacing: 8) {
                                Picker("", selection: Binding(get: { settings.ambienceStyle },
                                                              set: { MusicControl.select($0) })) {
                                    ForEach(AmbienceStyle.allCases) { s in
                                        Label(s.title, systemImage: s.symbol).tag(s)
                                    }
                                }
                                .pickerStyle(.menu)
                                .frame(width: 140)
                                Button {
                                    MusicControl.togglePlay()
                                } label: { Image(systemName: MusicControl.isOn ? "pause.fill" : "play.fill") }
                                .help(MusicControl.isOn ? "Pause" : "Play")
                            }
                            .controlSize(.small)
                        }
                        separator
                        row("Music volume", "\(Int(settings.ambienceVolume * 100))%", symbol: "speaker.wave.3.fill") {
                            HStack(spacing: 10) {
                                Button("Open Music") { MainWindowController.shared.state.section = .music }
                                    .buttonStyle(.link)
                                    .font(Theme.label(11.5, .medium))
                                Slider(value: $settings.ambienceVolume, in: 0...1)
                                    .frame(width: 160)
                                    .disabled(settings.ambienceStyle == .off)
                            }
                        }
                        separator
                        row("Haptics", "A gentle tap on the trackpad for lucky bites.", symbol: "hand.tap.fill") {
                            Toggle("", isOn: $settings.hapticsOn)
                        }
                    }

                    group("System") {
                        row("Launch at login", loginError ?? "Start fishing when you log in.", symbol: "power",
                            subtitleColor: loginError == nil ? Theme.secondary : Color(hex: 0xFF8A80)) {
                            Toggle("", isOn: Binding(get: { launchAtLogin }, set: setLaunchAtLogin))
                        }
                        if Updates.shared.isEnabled {
                            separator
                            row("Check for updates automatically", updateSubtitle, symbol: "arrow.down.circle.fill") {
                                HStack(spacing: 8) {
                                    Button("Check Now") { Updates.shared.checkForUpdates() }
                                        .buttonStyle(.bordered).controlSize(.small)
                                    Toggle("", isOn: Binding(get: { autoUpdate }, set: {
                                        Updates.shared.automaticallyChecks = $0; autoUpdate = $0
                                    }))
                                }
                            }
                        }
                    }

                    group("Data") {
                        row("Reset progress", confirmReset ? "This erases every fish, all gold and upgrades. Sure?" : "Start over with an empty aquarium.",
                            symbol: "arrow.counterclockwise", subtitleColor: confirmReset ? Color(hex: 0xFF8A80) : Theme.secondary) {
                            HStack(spacing: 8) {
                                if confirmReset {
                                    Button("Cancel") { withAnimation { confirmReset = false } }
                                    Button("Erase everything") {
                                        game.reset()
                                        withAnimation { confirmReset = false }
                                    }
                                    .tint(.red)
                                    .buttonStyle(.borderedProminent)
                                } else {
                                    Button("Reset…") { withAnimation { confirmReset = true } }
                                }
                            }
                            .controlSize(.small)
                        }
                    }

                    About()
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 24)
                .frame(maxWidth: 720, alignment: .leading)
            }
            .scrollIndicators(.never)
        }
        .toggleStyle(.switch)
        .onAppear { launchAtLogin = SMAppService.mainApp.status == .enabled }
    }

    private func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            loginError = "Couldn't change this: \(error.localizedDescription)"
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    private var separator: some View {
        Rectangle().fill(Color.white.opacity(0.06)).frame(height: 0.6).padding(.leading, 52)
    }

    private func group<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .tracking(1.1)
                .foregroundStyle(Theme.tertiary)
                .padding(.leading, 4)
            VStack(spacing: 0) { content() }
                .card(radius: 14, hoverable: false)
        }
    }

    private func row<Trailing: View>(_ title: String, _ subtitle: String, symbol: String,
                                     subtitleColor: Color = Theme.secondary,
                                     @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 28, height: 28)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.accent.opacity(0.12)))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Theme.label(13, .semibold)).foregroundStyle(.white)
                Text(subtitle).font(Theme.label(11.5, .regular)).foregroundStyle(subtitleColor)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            trailing().labelsHidden()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
    }
}

private struct About: View {
    var body: some View {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        HStack(spacing: 14) {
            Image(systemName: "fish.fill")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 44, height: 44)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.accent.opacity(0.12)))
            VStack(alignment: .leading, spacing: 2) {
                Text("NotchFish \(version)").font(Theme.label(13, .bold)).foregroundStyle(.white)
                Text("Made with ♥ for people who'd rather be fishing.")
                    .font(Theme.label(11.5)).foregroundStyle(Theme.secondary)
                Text("Pixel art & sounds generated in code. No tracking, no accounts.")
                    .font(Theme.label(10.5)).foregroundStyle(Theme.tertiary)
            }
            Spacer()
        }
        .padding(14)
        .card(radius: 14, hoverable: false)
    }
}
