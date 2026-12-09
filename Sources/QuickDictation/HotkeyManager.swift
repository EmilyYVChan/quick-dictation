import Carbon.HIToolbox

/// Global ⌃⌥⌘D hotkey via Carbon RegisterEventHotKey (needs no Input Monitoring permission).
@MainActor
final class HotkeyManager {
    private let onPress: @MainActor () -> Void
    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?

    init(onPress: @escaping @MainActor () -> Void) {
        self.onPress = onPress
    }

    /// Returns false if the handler can't be installed or ⌃⌥⌘D is already taken.
    func register() -> Bool {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let me = Unmanaged.passUnretained(self).toOpaque()
        let installed = InstallEventHandler(GetApplicationEventTarget(), { _, _, userData in
            guard let userData else { return noErr }
            // Carbon delivers hotkey events on the main thread.
            MainActor.assumeIsolated {
                Unmanaged<HotkeyManager>.fromOpaque(userData).takeUnretainedValue().onPress()
            }
            return noErr
        }, 1, &spec, me, &handlerRef)
        guard installed == noErr else { return false }

        let id = EventHotKeyID(signature: OSType(0x5144_4354) /* 'QDCT' */, id: 1)
        let status = RegisterEventHotKey(UInt32(kVK_ANSI_D), UInt32(controlKey | optionKey | cmdKey),
                                         id, GetApplicationEventTarget(), 0, &hotKeyRef)
        return status == noErr
    }
}
