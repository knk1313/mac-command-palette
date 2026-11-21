import AppKit

/// アプリ自体を操作するコマンドの定義(設定を開く、ログイン時の起動、終了)。
///
/// ウィンドウのコマンドと同じく登録するので、ショートカットを割り当てたり、
/// 将来のランチャーから呼び出したりできる。既定のショートカットはない。
@MainActor
enum AppCommands {
    static let openSettings: CommandID = "app.openSettings"
    static let toggleLaunchAtLogin: CommandID = "app.toggleLaunchAtLogin"
    static let quit: CommandID = "app.quit"

    static func section(openSettings showSettings: @escaping @MainActor () -> Void) -> [AppCommand] {
        [
            AppCommand(id: openSettings, title: "設定…", perform: showSettings),
            AppCommand(
                id: toggleLaunchAtLogin,
                title: "ログイン時に起動",
                isChecked: { LoginItem.isEnabled },
                perform: toggleLoginItem
            ),
            AppCommand(id: quit, title: "mac-command-palette を終了", perform: { NSApp.terminate(nil) }),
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
