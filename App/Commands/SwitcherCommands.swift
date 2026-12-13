import Carbon.HIToolbox

/// ウィンドウの切り替え(⌥⇥)のコマンドの定義。
///
/// 既定は ⌥⇥ と ⇧⌥⇥。macOS 標準のアプリの切り替え(⌘⇥)はそのまま残す。
/// ID は保存のキーになるので、一度決めたら変えない。
@MainActor
enum SwitcherCommands {
    static let next: CommandID = "switcher.next"
    static let previous: CommandID = "switcher.previous"

    static func section(step: @escaping @MainActor (_ id: CommandID, _ backward: Bool) -> Void) -> [AppCommand] {
        [
            AppCommand(
                id: next,
                title: "ウィンドウを切り替える",
                defaultShortcut: KeyCombo(keyCode: kVK_Tab, carbonModifiers: optionKey),
                perform: { step(next, false) }
            ),
            AppCommand(
                id: previous,
                title: "ウィンドウを切り替える(逆順)",
                defaultShortcut: KeyCombo(keyCode: kVK_Tab, carbonModifiers: optionKey | shiftKey),
                perform: { step(previous, true) }
            ),
        ]
    }
}
