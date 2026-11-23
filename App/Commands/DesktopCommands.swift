import Carbon.HIToolbox

/// デスクトップを操作するコマンドの定義。
@MainActor
enum DesktopCommands {
    static let showDesktop: CommandID = "desktop.show"

    static func section(showDesktop toggle: @escaping @MainActor () -> Void) -> [AppCommand] {
        [
            AppCommand(
                id: showDesktop,
                title: "デスクトップを表示",
                defaultShortcut: KeyCombo(keyCode: kVK_ANSI_D, carbonModifiers: controlKey | optionKey),
                perform: toggle
            ),
        ]
    }
}
