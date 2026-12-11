import Foundation
import Combine

/// Pomodoro-style focus timer. Ticked by the platform alongside the game.
/// While focusing, the fisher earns a gold bonus (Game.focusBonus) and the soundscape plays.
final class FocusTimer: ObservableObject {
    static let shared = FocusTimer()

    enum Mode: String, Codable { case idle, focus, shortBreak, longBreak
        var isBreak: Bool { self == .shortBreak || self == .longBreak }
        var title: String {
            switch self {
            case .idle: return "Ready"
            case .focus: return "Focus"
            case .shortBreak: return "Short break"
            case .longBreak: return "Long break"
            }
        }
    }

    enum Event { case started(Mode), finished(Mode), stopped }

    static let gameBonus = 0.25          // +25% gold while focusing
    static let longBreakEvery = 4

    @Published private(set) var mode: Mode = .idle
    @Published private(set) var remaining: Double = 0   // seconds
    @Published private(set) var total: Double = 0
    @Published private(set) var paused = false
    /// Focus sessions completed today (resets at midnight).
    @Published private(set) var completedToday = 0
    /// Minutes focused today.
    @Published private(set) var focusedSecondsToday: Double = 0

    private var day = ""
    private var listeners: [(Event) -> Void] = []
    private var settings: AppSettings { AppSettings.shared }

    var isFocusing: Bool { mode == .focus && !paused }
    var progress: Double { total > 0 ? 1 - remaining / total : 0 }
    var isActive: Bool { mode != .idle }

    private init() {
        let d = UserDefaults.standard
        day = d.string(forKey: "focus.day") ?? ""
        completedToday = d.integer(forKey: "focus.completed")
        focusedSecondsToday = d.double(forKey: "focus.seconds")
        rollDay()
    }

    func on(_ l: @escaping (Event) -> Void) { listeners.append(l) }
    private func emit(_ e: Event) { listeners.forEach { $0(e) } }

    // MARK: Controls

    func startFocus() { begin(.focus, minutes: settings.focusMinutes) }
    func startBreak(long: Bool = false) { begin(long ? .longBreak : .shortBreak, minutes: long ? settings.longBreakMinutes : settings.breakMinutes) }
    func togglePause() { guard mode != .idle else { return }; paused.toggle() }

    /// Skip to the next phase (focus → break, break → focus).
    func skip() {
        switch mode {
        case .idle: startFocus()
        case .focus: finish()
        case .shortBreak, .longBreak: startFocus()
        }
    }

    func stop() {
        guard mode != .idle else { return }
        mode = .idle; remaining = 0; total = 0; paused = false
        emit(.stopped)
    }

    // MARK: Tick

    func tick(_ dt: Double) {
        guard mode != .idle, !paused else { return }
        rollDay()
        if mode == .focus { focusedSecondsToday += dt }
        remaining = max(0, remaining - dt)
        if remaining <= 0 { finish() }
    }

    private func begin(_ m: Mode, minutes: Int) {
        mode = m
        total = Double(max(1, minutes) * 60)
        remaining = total
        paused = false
        emit(.started(m))
    }

    private func finish() {
        let ended = mode
        if ended == .focus {
            completedToday += 1
            persist()
        }
        emit(.finished(ended))
        switch ended {
        case .focus:
            startBreak(long: completedToday % FocusTimer.longBreakEvery == 0)
        case .shortBreak, .longBreak:
            if settings.autoContinue { startFocus() } else { mode = .idle; remaining = 0; total = 0 }
        case .idle: break
        }
    }

    private func rollDay() {
        let today = Game.dayString(Date())
        if day != today { day = today; completedToday = 0; focusedSecondsToday = 0; persist() }
    }

    func persist() {
        let d = UserDefaults.standard
        d.set(day, forKey: "focus.day")
        d.set(completedToday, forKey: "focus.completed")
        d.set(focusedSecondsToday, forKey: "focus.seconds")
    }

    static func format(_ seconds: Double) -> String {
        let s = Int(seconds.rounded(.up))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}
