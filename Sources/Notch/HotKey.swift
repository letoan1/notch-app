import Carbon.HIToolbox

/// Phím tắt toàn cục qua Carbon RegisterEventHotKey: không cần quyền Accessibility.
/// Mỗi phím một `id` riêng: handler của mọi HotKey đều nhận sự kiện, nên chỉ chạy khi id khớp.
final class HotKey {
    var onPress: (() -> Void)?

    private let id: UInt32
    private var ref: EventHotKeyRef?
    private var handler: EventHandlerRef?

    init(id: UInt32 = 1) { self.id = id }

    func register(keyCode: UInt32, modifiers: UInt32) {
        unregister()
        if handler == nil {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
                guard let context else { return OSStatus(eventNotHandledErr) }
                let me = Unmanaged<HotKey>.fromOpaque(context).takeUnretainedValue()
                var hit = EventHotKeyID()
                GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                  nil, MemoryLayout<EventHotKeyID>.size, nil, &hit)
                guard hit.id == me.id else { return OSStatus(eventNotHandledErr) }
                me.onPress?()
                return noErr
            }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
        }
        let hid = EventHotKeyID(signature: OSType(0x4E54_4348), id: id) // 'NTCH'
        RegisterEventHotKey(keyCode, modifiers, hid, GetApplicationEventTarget(), 0, &ref)
    }

    func unregister() {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
    }
}
