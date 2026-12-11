import AppKit
import Darwin

/// Records *why* the app went away, to ~/Library/Application Support/NotchFish/exit.log.
/// Covers: normal terminate (with the Apple Event sender, e.g. Dock / another app / logout),
/// fatal signals (SIGTERM, SIGSEGV, …), uncaught ObjC exceptions, and plain exit() calls.
enum ExitLog {
    private static var fd: Int32 = -1
    private static var path: String = ""

    static func install() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("NotchFish", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        path = dir.appendingPathComponent("exit.log").path
        // Keep the log small.
        if let a = try? FileManager.default.attributesOfItem(atPath: path), (a[.size] as? Int ?? 0) > 64_000 {
            try? FileManager.default.removeItem(atPath: path)
        }
        fd = open(path, O_WRONLY | O_CREAT | O_APPEND, 0o644)
        write("launch pid=\(getpid()) version=\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] ?? "?")")

        // A write to a closed pipe/socket would otherwise kill the app silently, with no crash report.
        signal(SIGPIPE, SIG_IGN)

        for sig in [SIGTERM, SIGHUP, SIGINT, SIGQUIT, SIGSEGV, SIGBUS, SIGILL, SIGABRT, SIGFPE, SIGTRAP] {
            signal(sig) { s in
                ExitLog.rawWrite("signal \(s)")
                signal(s, SIG_DFL)
                raise(s)
            }
        }
        NSSetUncaughtExceptionHandler { e in
            ExitLog.rawWrite("uncaught exception \(e.name.rawValue): \(e.reason ?? "") \(e.callStackSymbols.prefix(12).joined(separator: " | "))")
        }
        atexit { ExitLog.rawWrite("exit()") }
    }

    /// Called from applicationShouldTerminate: who asked us to quit?
    static func logTerminateRequest() {
        var who = "in-app"
        if let ev = NSAppleEventManager.shared().currentAppleEvent {
            let pid = ev.attributeDescriptor(forKeyword: keySenderPIDAttr)?.int32Value ?? 0
            let name = pid > 0 ? (NSRunningApplication(processIdentifier: pid)?.localizedName ?? "pid \(pid)") : "?"
            let reason = ev.attributeDescriptor(forKeyword: kAEQuitReason)?.typeCodeValue ?? 0
            who = "apple-event from \(name) reason=\(fourCC(reason))"
        } else if let e = NSApp.currentEvent, e.type == .keyDown {
            who = "key \(e.charactersIgnoringModifiers ?? "") mods=\(e.modifierFlags.rawValue)"
        } else if let e = NSApp.currentEvent {
            who = "event type=\(e.type.rawValue)"
        }
        write("terminate requested: \(who)")
    }

    static func write(_ msg: String) { rawWrite(msg) }

    fileprivate static func rawWrite(_ msg: String) {
        guard fd >= 0 else { return }
        let line = "\(Date().formatted(.iso8601)) \(msg)\n"
        line.withCString { p in _ = Darwin.write(fd, p, strlen(p)) }
    }

    private static func fourCC(_ v: UInt32) -> String {
        guard v != 0 else { return "none" }
        let b = [24, 16, 8, 0].map { UInt8((v >> $0) & 0xFF) }
        return String(bytes: b, encoding: .macOSRoman) ?? "\(v)"
    }
}
