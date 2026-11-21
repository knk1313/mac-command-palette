import AppKit
import ApplicationServices

/// アクセシビリティの権限の確認と、システム設定を開く処理。
enum AccessibilityPermission {
    /// 許可されているか。AX API は呼び出しのたびに権限を確かめるので、
    /// 許可された直後からアプリを再起動しなくてもウィンドウを操作できる。
    static var isGranted: Bool {
        AXIsProcessTrusted()
    }

    /// 権限を確かめる。prompt が true なら、許可がないときに macOS 標準のダイアログを出す。
    @discardableResult
    static func check(prompt: Bool) -> Bool {
        // kAXTrustedCheckOptionPrompt はグローバル変数で Swift 6 では並行性の警告になるため、値を直接書く
        let options = ["AXTrustedCheckOptionPrompt": prompt] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    /// 「プライバシーとセキュリティ」→「アクセシビリティ」を開く。
    static func openSystemSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else { return }
        NSWorkspace.shared.open(url)
    }
}
