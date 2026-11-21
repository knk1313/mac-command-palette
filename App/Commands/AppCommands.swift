import AppKit
import Carbon.HIToolbox

/// アプリ自体を操作するコマンドの定義(設定を開く、ログイン時の起動、終了)。
///
/// ウィンドウのコマンドと同じく登録するので、ショートカットを割り当てたり、
/// 将来のランチャーから呼び出したりできる。どのアプリでも効く既定のショートカットはなく、
/// 設定…と終了には、メニューを開いている間だけ効く ⌘, と ⌘Q を付ける。
@MainActor
enum AppCommands {
    static let openSettings: CommandID = "app.openSettings"
    static let toggleLaunchAtLogin: CommandID = "app.toggleLaunchAtLogin"
    static let quit: CommandID = "app.quit"

    static func section(openSettings showSettings: @escaping @MainActor () -> Void) -> [AppCommand] {
        [
            AppCommand(
                id: openSettings,
                title: "設定…",
                menuShortcut: KeyCombo(keyCode: kVK_ANSI_Comma, carbonModifiers: cmdKey),
                perform: showSettings
            ),
            AppCommand(
                id: toggleLaunchAtLogin,
                title: "ログイン時に起動",
                isChecked: { LoginItem.isEnabled },
                perform: toggleLoginItem
            ),
            AppCommand(
                id: quit,
                title: "mac-command-palette を終了",
                menuShortcut: KeyCombo(keyCode: kVK_ANSI_Q, carbonModifiers: cmdKey),
                perform: { NSApp.terminate(nil) }
            ),
        ]
    }

    private static func toggleLoginItem() {
        do {
            try LoginItem.setEnabled(!LoginItem.isEnabled)
        } catch {
            NSApp.activate()
            let alert = NSAlert(error: error)
            alert.messageText = "ログイン時の起動を切り替えられませんでした"
            alert.runModal()
        }
    }
}
