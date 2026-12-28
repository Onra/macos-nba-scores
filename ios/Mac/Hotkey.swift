import AppKit
import Carbon.HIToolbox

/// ⌥⌘B opens or closes the panel from anywhere. Carbon's hot keys need no Accessibility permission.
@MainActor
enum Hotkey {
    private static var ref: EventHotKeyRef?
    private static var action: () -> Void = {}

    static func register(_ action: @escaping () -> Void) {
        guard ref == nil else { return }
        Hotkey.action = action
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { Hotkey.action() }
            }
            return noErr
        }, 1, &spec, nil, nil)
        // "MNYT"
        let id = EventHotKeyID(signature: 0x4D4E_5954, id: 1)
        RegisterEventHotKey(UInt32(kVK_ANSI_B), UInt32(cmdKey | optionKey), id, GetApplicationEventTarget(), 0, &ref)
    }
}
