import Carbon.HIToolbox
import Darwin

/// Registers system-wide hotkeys through Carbon's `RegisterEventHotKey` API.
///
/// Carbon hotkeys are delivered only to this process instead of being typed
/// into the frontmost application, and they do not require Input Monitoring.
/// Registration failures are returned as `HotkeyError` values so one bad
/// binding does not prevent the rest from working.
final class HotkeyManager {
    typealias Handler = () -> Void

    private static let signature: OSType = 0x574E444D // 'WNDM'

    private var eventHandlerRef: EventHandlerRef?
    private var hotKeyRefs: [UInt32: EventHotKeyRef] = [:]
    private var handlers: [UInt32: Handler] = [:]

    private init(eventHandlerRef: EventHandlerRef?) {
        self.eventHandlerRef = eventHandlerRef
    }

    static func create() -> Result<HotkeyManager, HotkeyError> {
        let manager = HotkeyManager(eventHandlerRef: nil)
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        var ref: EventHandlerRef?
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            windmanHotKeyHandler,
            1,
            &eventType,
            Unmanaged.passUnretained(manager).toOpaque(),
            &ref
        )
        guard status == noErr, let ref else {
            return .failure(.handlerInstallFailed(status: status))
        }
        manager.eventHandlerRef = ref
        return .success(manager)
    }

    deinit {
        for ref in hotKeyRefs.values {
            UnregisterEventHotKey(ref)
        }
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
        }
    }

    /// Registers `combo` under a unique `id`.
    @discardableResult
    func register(_ combo: KeyCombo, id: UInt32, handler: @escaping Handler) -> Result<Void, HotkeyError> {
        guard handlers[id] == nil else {
            return .failure(.duplicateID(id))
        }

        var hotKeyRef: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: Self.signature, id: id)
        let status = RegisterEventHotKey(
            combo.keyCode,
            combo.modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )

        guard status == noErr, let hotKeyRef else {
            return .failure(.registrationFailed(
                keyCode: combo.keyCode,
                modifiers: combo.modifiers,
                status: status
            ))
        }

        hotKeyRefs[id] = hotKeyRef
        handlers[id] = handler
        return .success(())
    }

    fileprivate func handleHotKey(id: UInt32) {
        handlers[id]?()
    }
}

private func windmanHotKeyHandler(
    _: EventHandlerCallRef?,
    _ event: EventRef?,
    _ userData: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let event, let userData else {
        return OSStatus(eventNotHandledErr)
    }

    var hotKeyID = EventHotKeyID()
    let status = GetEventParameter(
        event,
        EventParamName(kEventParamDirectObject),
        EventParamType(typeEventHotKeyID),
        nil,
        MemoryLayout<EventHotKeyID>.size,
        nil,
        &hotKeyID
    )
    guard status == noErr else {
        return status
    }

    let manager = Unmanaged<HotkeyManager>.fromOpaque(userData).takeUnretainedValue()
    manager.handleHotKey(id: hotKeyID.id)
    return noErr
}
