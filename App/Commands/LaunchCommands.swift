import Carbon.HIToolbox

/// よく使うアプリを呼び出すコマンドの定義。
///
/// 押すと、アプリを前面に出す。起動していなければ起動する。
/// 一覧は LaunchItemStore に保存し、設定画面で足したり消したりできる。ここには最初から入れておくアプリを書く。
/// ID はバンドル ID ではなくアプリの名前で付ける。保存のキーになるので、一度決めたら変えない。
@MainActor
enum LaunchCommands {
    static let defaultItems: [LaunchItem] = [
        LaunchItem(id: "launch.line", title: "LINE", bundleIDs: ["jp.naver.line.mac"]),
        LaunchItem(id: "launch.cmux", title: "cmux", bundleIDs: ["com.cmuxterm.app"]),
        LaunchItem(id: "launch.chrome", title: "Google Chrome", bundleIDs: ["com.google.Chrome"]),
        LaunchItem(id: "launch.systemSettings", title: "システム設定", bundleIDs: ["com.apple.systempreferences"]),
        LaunchItem(id: "launch.slack", title: "Slack", bundleIDs: ["com.tinyspeck.slackmacgap"]),
        LaunchItem(id: "launch.claude", title: "Claude", bundleIDs: ["com.anthropic.claudefordesktop"]),
        // ChatGPT は配布元によってバンドル ID が違う
        LaunchItem(id: "launch.chatgpt", title: "ChatGPT", bundleIDs: ["com.openai.chat", "com.openai.codex"]),
        LaunchItem(id: "launch.muse", title: "Muse", bundleIDs: ["com.meta.endo"]),
        LaunchItem(id: "launch.zoom", title: "Zoom", bundleIDs: ["us.zoom.xos"]),
        LaunchItem(id: "launch.teams", title: "Microsoft Teams", bundleIDs: ["com.microsoft.teams2", "com.microsoft.teams"]),
        LaunchItem(id: "launch.vscode", title: "Visual Studio Code", bundleIDs: ["com.microsoft.VSCode"]),
    ]

    /// 最初から入っているアプリの既定のショートカット。⌃⌥ + キーで、ウィンドウの操作と同じ修飾キーにそろえる。
    /// 利用者が足したアプリには既定のショートカットはなく、設定画面で割り当てる
    private static let defaultKeyCodes: [CommandID: Int] = [
        "launch.line": kVK_ANSI_L,
        "launch.cmux": kVK_ANSI_C,
        "launch.chrome": kVK_ANSI_G,
        "launch.systemSettings": kVK_ANSI_Period,
        "launch.slack": kVK_ANSI_S,
        "launch.claude": kVK_ANSI_1,
        "launch.chatgpt": kVK_ANSI_2,
        "launch.muse": kVK_ANSI_3,
        "launch.zoom": kVK_ANSI_Z,
        "launch.teams": kVK_ANSI_T,
        "launch.vscode": kVK_ANSI_V,
    ]

    /// 最初から入っているアプリすべての既定のショートカット。
    /// 利用者が一覧から外したアプリの分も含むので、「既定に戻す」で一覧と一緒に戻せる
    static var defaultKeyBindings: [CommandID: KeyCombo] {
        defaultKeyCodes.mapValues(defaultCombo)
    }

    private static func defaultCombo(_ keyCode: Int) -> KeyCombo {
        KeyCombo(keyCode: keyCode, carbonModifiers: controlKey | optionKey)
    }

    static func section(items: [LaunchItem]) -> [AppCommand] {
        items.map { item in
            AppCommand(
                id: item.id,
                title: item.title,
                defaultShortcut: defaultKeyCodes[item.id].map(defaultCombo),
                perform: { AppLauncher.open(item) }
            )
        }
    }
}
