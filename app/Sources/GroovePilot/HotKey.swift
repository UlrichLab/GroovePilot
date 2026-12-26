import Carbon.HIToolbox
import GroovePilotCore

/// System-wide shortcut with press and release. Needs no Accessibility permission.
final class HotKey {
    static var choices: [(name: String, code: Int, mods: Int)] { [
   
        ("⌃⌥S", kVK_ANSI_S, controlKey | optionKey), (L("⌃⌥Leertaste", "⌃⌥Space"), kVK_Space, controlKey | optionKey), ("F6", kVK_F6, 0),
    ] }
    private var ref: EventHotKeyRef?
    private let down: () -> Void, up: () -> Void

    init(down: @escaping () -> Void, up: @escaping () -> Void) {
        self.down = down
        self.up = up
        var types = [kEventHotKeyPressed, kEventHotKeyReleased].map { EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0)) }
        InstallEventHandler(GetApplicationEventTarget(), { _, e, ctx in
            let me = Unmanaged<HotKey>.fromOpaque(ctx!).takeUnretainedValue()
            GetEventKind(e) == UInt32(kEventHotKeyPressed) ? me.down() : me.up()
            return noErr
        }, 2, &types, Unmanaged.passUnretained(self).toOpaque(), nil)
    }

    /// Returns false when another app already owns the shortcut.
    func register(_ i: Int) -> Bool {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
        let c = Self.choices[i]
        return RegisterEventHotKey(UInt32(c.code), UInt32(c.mods), EventHotKeyID(signature: 0x47525650, id: 1), GetApplicationEventTarget(), 0, &ref) == noErr
    }
}
