import AppKit

// STUB — owned by the Window agent.
final class MainWindowController {
    static let shared = MainWindowController()
    var game: Game!
    func show(_ section: MainSection = .aquarium) {}
}
