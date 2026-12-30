import Carbon.HIToolbox

/// A system-wide key that reports press and release and needs no permission.
@MainActor
final class HotKey {
    private static var keys: [UInt32: HotKey] = [:]
    private static var handler: EventHandlerRef?
    private static var lastID: UInt32 = 0

    private let id: UInt32
    private var ref: EventHotKeyRef?
    private let onPress: () -> Void
    private let onRelease: () -> Void

    /// nil if the system refuses the key.
    init?(key: Int, modifiers: Int = 0, onPress: @escaping () -> Void, onRelease: @escaping () -> Void = {}) {
        self.onPress = onPress
        self.onRelease = onRelease
        Self.lastID += 1
        id = Self.lastID
        Self.installHandler()
        let status = RegisterEventHotKey(UInt32(key), UInt32(modifiers), EventHotKeyID(signature: 0x4E6F_6921, id: id), GetApplicationEventTarget(), 0, &ref)
        guard status == noErr else { return nil }
        Self.keys[id] = self
    }

    func unregister() {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
        Self.keys[id] = nil
    }

    private static func installHandler() {
        guard handler == nil else { return }
        var types = [kEventHotKeyPressed, kEventHotKeyReleased].map {
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0))
        }
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &id)
            let pressed = GetEventKind(event) == UInt32(kEventHotKeyPressed)
            let key = id.id
            MainActor.assumeIsolated { // Carbon delivers on the main thread
                guard let hotKey = HotKey.keys[key] else { return }
                pressed ? hotKey.onPress() : hotKey.onRelease()
            }
            return noErr
        }, types.count, &types, nil, &handler)
    }
}
