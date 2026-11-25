import Carbon.HIToolbox

/// よく使うアプリを呼び出すコマンドの定義。
///
/// 押すと、アプリを前面に出す。起動していなければ起動する。
/// ID はバンドル ID ではなくアプリの名前で付ける。保存のキーになるので、一度決めたら変えない。
@MainActor
enum LaunchCommands {
    struct App {
        let id: CommandID
        let title: String
        /// 候補を先に書いた順に探す
        let bundleIDs: [String]
        let keyCode: Int
    }

    static let apps: [App] = [
        App(id: "launch.line", title: "LINE", bundleIDs: ["jp.naver.line.mac"], keyCode: kVK_ANSI_L),
        App(id: "launch.cmux", title: "cmux", bundleIDs: ["com.cmuxterm.app"], keyCode: kVK_ANSI_C),
        App(id: "launch.chrome", title: "Google Chrome", bundleIDs: ["com.google.Chrome"], keyCode: kVK_ANSI_G),
        App(id: "launch.systemSettings", title: "システム設定", bundleIDs: ["com.apple.systempreferences"], keyCode: kVK_ANSI_Period),
        App(id: "launch.slack", title: "Slack", bundleIDs: ["com.tinyspeck.slackmacgap"], keyCode: kVK_ANSI_S),
        App(id: "launch.claude", title: "Claude", bundleIDs: ["com.anthropic.claudefordesktop"], keyCode: kVK_ANSI_1),
        // ChatGPT は配布元によってバンドル ID が違う
        App(id: "launch.chatgpt", title: "ChatGPT", bundleIDs: ["com.openai.chat", "com.openai.codex"], keyCode: kVK_ANSI_2),
        App(id: "launch.muse", title: "Muse", bundleIDs: ["com.meta.endo"], keyCode: kVK_ANSI_3),
        App(id: "launch.zoom", title: "Zoom", bundleIDs: ["us.zoom.xos"], keyCode: kVK_ANSI_Z),
        App(id: "launch.teams", title: "Microsoft Teams", bundleIDs: ["com.microsoft.teams2", "com.microsoft.teams"], keyCode: kVK_ANSI_T),
        App(id: "launch.vscode", title: "Visual Studio Code", bundleIDs: ["com.microsoft.VSCode"], keyCode: kVK_ANSI_V),
    ]

    /// 既定は ⌃⌥ + キー。ウィンドウの操作と同じ修飾キーにそろえる
    static func section() -> [AppCommand] {
        apps.map { app in
            AppCommand(
                id: app.id,
                title: app.title,
                defaultShortcut: KeyCombo(keyCode: app.keyCode, carbonModifiers: controlKey | optionKey),
                perform: { AppLauncher.open(bundleIDs: app.bundleIDs) }
            )
        }
    }
}
