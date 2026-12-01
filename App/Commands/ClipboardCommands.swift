import Carbon.HIToolbox

/// クリップボードの履歴のコマンドの定義。
///
/// 既定のショートカットは ⌃⌥H(History)。⌃⌥V は Visual Studio Code の呼び出しに使っているので避けた。
/// ID は保存のキーになるので、一度決めたら変えない。
@MainActor
enum ClipboardCommands {
    static let showHistory: CommandID = "clipboard.showHistory"

    static func section(showHistory perform: @escaping @MainActor () -> Void) -> [AppCommand] {
        [
            AppCommand(
                id: showHistory,
                title: "クリップボードの履歴…",
                defaultShortcut: KeyCombo(keyCode: kVK_ANSI_H, carbonModifiers: controlKey | optionKey),
                perform: perform
            ),
        ]
    }
}
