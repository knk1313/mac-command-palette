import AppKit
import Carbon.HIToolbox

/// 履歴の文字をクリップボードに入れ、前面のアプリに貼り付ける。
@MainActor
enum ClipboardPaster {
    /// 文字だけをクリップボードに入れる。コピー元としてこのアプリのバンドル ID を付ける
    static func copy(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        pasteboard.setString(Bundle.main.bundleIdentifier ?? "", forType: ClipboardMonitor.sourceType)
    }

    /// 前面のアプリに ⌘V を送る。
    ///
    /// キー入力を送るにはアクセシビリティの許可が要る(ウィンドウの操作と同じ許可)。許可がなければ送らずに false。
    /// キーコードは物理的な位置なので、Dvorak などの配列では V の位置のキーになる。
    @discardableResult
    static func sendPasteKeystroke() -> Bool {
        guard AccessibilityPermission.isGranted else { return false }
        let source = CGEventSource(stateID: .combinedSessionState)
        let keyCode = CGKeyCode(kVK_ANSI_V)
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false)
        else { return false }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
        return true
    }
}
