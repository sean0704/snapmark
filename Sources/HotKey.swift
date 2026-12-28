import AppKit
import Carbon

/// 全域快捷鍵 ⇧⌘2 和 ⌃⇧⌘2（Carbon RegisterEventHotKey，不需要「輔助使用」權限）
@MainActor
final class HotKeyManager {
    var onPress: (() -> Void)?
    private var hotKeyRefs: [EventHotKeyRef?] = []
    private var handlerRef: EventHandlerRef?

    init() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                 eventKind: UInt32(kEventHotKeyPressed))
        let selfPointer = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, _, userData -> OSStatus in
            guard let userData = userData else { return OSStatus(eventNotHandledErr) }
            // Carbon 的快捷鍵事件在主執行緒送來
            MainActor.assumeIsolated {
                let manager = Unmanaged<HotKeyManager>.fromOpaque(userData).takeUnretainedValue()
                manager.onPress?()
            }
            return noErr
        }, 1, &spec, selfPointer, &handlerRef)
    }

    /// 註冊 ⇧⌘2 和 ⌃⇧⌘2，兩個都成功才回傳 true
    @discardableResult
    func register() -> Bool {
        let modifiers = [cmdKey | shiftKey, cmdKey | shiftKey | controlKey]
        var allRegistered = true
        for (index, modifier) in modifiers.enumerated() {
            let hotKeyID = EventHotKeyID(signature: OSType(0x534E_4150), id: UInt32(index + 1)) // 'SNAP'
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(UInt32(kVK_ANSI_2), UInt32(modifier), hotKeyID,
                                             GetApplicationEventTarget(), 0, &ref)
            if status == noErr { hotKeyRefs.append(ref) } else { allRegistered = false }
        }
        return allRegistered
    }
}
