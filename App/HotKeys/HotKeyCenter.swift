import Carbon.HIToolbox
import os

/// Carbon の RegisterEventHotKey でグローバルホットキーを登録する。
///
/// 外部ライブラリを使わず、アクセシビリティの権限がなくても動く。
/// イベントはメインスレッドのイベントループで届く。
@MainActor
final class HotKeyCenter {
    private static let signature: OSType = 0x4D43_504C // 'MCPL'
    private static let logger = Logger(subsystem: "dev.local.mac-command-palette", category: "HotKey")

    private var hotKeyRefs: [UInt32: EventHotKeyRef] = [:]
    private var handlers: [UInt32: @MainActor () -> Void] = [:]
    private var nextID: UInt32 = 1
    private var eventHandler: EventHandlerRef?

    /// ホットキーを登録する。ほかのアプリが同じ組み合わせを使っているなどで失敗したら false。
    @discardableResult
    func register(_ combo: KeyCombo, handler: @escaping @MainActor () -> Void) -> Bool {
        installEventHandlerIfNeeded()

        let id = nextID
        nextID += 1

        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            combo.keyCode,
            combo.carbonModifiers,
            EventHotKeyID(signature: Self.signature, id: id),
            GetApplicationEventTarget(),
            0,
            &ref
        )
        guard status == noErr, let ref else {
            Self.logger.error("ホットキーを登録できませんでした: keyCode=\(combo.keyCode) status=\(status)")
            return false
        }
        hotKeyRefs[id] = ref
        handlers[id] = handler
        return true
    }

    func unregisterAll() {
        for ref in hotKeyRefs.values {
            UnregisterEventHotKey(ref)
        }
        hotKeyRefs.removeAll()
        handlers.removeAll()
    }

    fileprivate func handleHotKey(id: UInt32) {
        handlers[id]?()
    }

    private func installEventHandlerIfNeeded() {
        guard eventHandler == nil else { return }
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        InstallEventHandler(
            GetApplicationEventTarget(),
            hotKeyEventHandler,
            1,
            &eventType,
            Unmanaged.passUnretained(self).toOpaque(),
            &eventHandler
        )
    }
}

/// Carbon から呼ばれる C の関数。userData に HotKeyCenter が入っている。
private func hotKeyEventHandler(
    _: EventHandlerCallRef?,
    event: EventRef?,
    userData: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let event, let userData else { return OSStatus(eventNotHandledErr) }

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
    guard status == noErr else { return status }

    let id = hotKeyID.id
    // ポインタは Sendable ではないので、アドレスの整数としてクロージャに渡す
    let address = UInt(bitPattern: userData)
    // アプリのイベントターゲットに登録したハンドラはメインスレッドで呼ばれる
    MainActor.assumeIsolated {
        guard let pointer = UnsafeRawPointer(bitPattern: address) else { return }
        let center = Unmanaged<HotKeyCenter>.fromOpaque(pointer).takeUnretainedValue()
        center.handleHotKey(id: id)
    }
    return noErr
}
