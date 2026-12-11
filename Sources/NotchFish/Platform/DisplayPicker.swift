import AppKit

/// Resolves the user's display choice to a screen, and lists the choices for menus/settings.
enum DisplayPicker {
    static func id(of screen: NSScreen) -> UInt32 {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }

    static func screen(for choice: String) -> NSScreen? {
        let screens = NSScreen.screens
        let notched = screens.first { $0.safeAreaInsets.top > 0 }
        let primary = screens.first   // the screen with the menu bar
        switch choice {
        case "primary":
            return primary
        case let c where c.hasPrefix("id:"):
            let want = UInt32(c.dropFirst(3)) ?? 0
            // A disconnected display falls back to auto.
            return screens.first { id(of: $0) == want } ?? notched ?? primary
        default:
            return notched ?? primary
        }
    }

    /// (choice, title) pairs: Auto, Menu-bar display, then every connected screen by name.
    static func options() -> [(String, String)] {
        var out: [(String, String)] = [("auto", "Auto (notch screen)"), ("primary", "Display with menu bar")]
        for s in NSScreen.screens {
            let notch = s.safeAreaInsets.top > 0 ? " · notch" : ""
            out.append(("id:\(id(of: s))", "\(s.localizedName)\(notch)"))
        }
        return out
    }
}
