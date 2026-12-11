import AppKit

ExitLog.install()
// A menu-bar game has no document windows most of the time — never let macOS reap it as "idle".
ProcessInfo.processInfo.disableAutomaticTermination("NotchFish is a live menu-bar game")
ProcessInfo.processInfo.disableSuddenTermination()

let app = NSApplication.shared
let appDelegate = AppDelegate()
app.delegate = appDelegate
app.setActivationPolicy(.accessory) // no Dock icon
app.run()
