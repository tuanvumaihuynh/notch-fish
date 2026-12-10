import AppKit
import Carbon

/// System-wide hotkeys via Carbon `RegisterEventHotKey` — needs no Accessibility/Input Monitoring permission,
/// and the key combo is consumed (it doesn't leak into the frontmost app).
final class HotKeys {
    static let shared = HotKeys()

    static let ctrlOpt = UInt32(controlKey | optionKey)

    private var handlers: [UInt32: () -> Void] = [:]
    private var refs: [EventHotKeyRef] = []
    private var installed = false

    @discardableResult
    func register(keyCode: Int, modifiers: UInt32, _ handler: @escaping () -> Void) -> Bool {
        installIfNeeded()
        let id = UInt32(handlers.count + 1)
        handlers[id] = handler
        var ref: EventHotKeyRef?
        let hkID = EventHotKeyID(signature: OSType(0x4E46_4953), id: id) // 'NFIS'
        let status = RegisterEventHotKey(UInt32(keyCode), modifiers, hkID, GetApplicationEventTarget(), 0, &ref)
        if status == noErr, let ref {
            refs.append(ref)
            return true
        }
        NSLog("NotchFish: failed to register hotkey \(keyCode) (status \(status))")
        return false
    }

    private func installIfNeeded() {
        guard !installed else { return }
        installed = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hk = EventHotKeyID()
            let err = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                        nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
            if err == noErr {
                let id = hk.id
                DispatchQueue.main.async { HotKeys.shared.handlers[id]?() }
            }
            return noErr
        }, 1, &spec, nil, nil)
    }
}
