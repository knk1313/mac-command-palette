import Carbon.HIToolbox

/// ウィンドウを動かすコマンドの定義。ID・表示名・既定のショートカットはここだけに書く。
@MainActor
enum WindowCommands {
    /// メニューと設定画面で区切り線を入れるまとまり
    static let groups: [[SnapAction]] = [
        [.leftHalf, .rightHalf, .maximize, .restore],
        [.topLeft, .topRight, .bottomLeft, .bottomRight],
        [.center],
        [.previousDisplay, .nextDisplay],
    ]

    static func id(for action: SnapAction) -> CommandID {
        CommandID("window.\(action.rawValue)")
    }

    /// 登録するコマンドのまとまり。実行すると perform に操作を渡す。
    static func sections(perform: @escaping @MainActor (SnapAction) -> Void) -> [[AppCommand]] {
        groups.map { group in
            group.map { action in
                AppCommand(
                    id: id(for: action),
                    title: title(for: action),
                    defaultShortcut: defaultShortcut(for: action),
                    perform: { perform(action) }
                )
            }
        }
    }

    static func title(for action: SnapAction) -> String {
        switch action {
        case .leftHalf: "左半分"
        case .rightHalf: "右半分"
        case .maximize: "最大化"
        case .restore: "元に戻す"
        case .topLeft: "左上 1/4"
        case .topRight: "右上 1/4"
        case .bottomLeft: "左下 1/4"
        case .bottomRight: "右下 1/4"
        case .center: "中央に配置"
        case .previousDisplay: "左のディスプレイへ"
        case .nextDisplay: "右のディスプレイへ"
        }
    }

    /// 既定は ⌃⌥ + キー。macOS 標準のショートカットとぶつかりにくい
    static func defaultShortcut(for action: SnapAction) -> KeyCombo {
        let controlOption = controlKey | optionKey
        let controlOptionShift = controlKey | optionKey | shiftKey
        return switch action {
        case .leftHalf: KeyCombo(keyCode: kVK_LeftArrow, carbonModifiers: controlOption)
        case .rightHalf: KeyCombo(keyCode: kVK_RightArrow, carbonModifiers: controlOption)
        case .maximize: KeyCombo(keyCode: kVK_UpArrow, carbonModifiers: controlOption)
        case .restore: KeyCombo(keyCode: kVK_DownArrow, carbonModifiers: controlOption)
        case .topLeft: KeyCombo(keyCode: kVK_ANSI_U, carbonModifiers: controlOption)
        case .topRight: KeyCombo(keyCode: kVK_ANSI_I, carbonModifiers: controlOption)
        case .bottomLeft: KeyCombo(keyCode: kVK_ANSI_J, carbonModifiers: controlOption)
        case .bottomRight: KeyCombo(keyCode: kVK_ANSI_K, carbonModifiers: controlOption)
        case .center: KeyCombo(keyCode: kVK_ANSI_C, carbonModifiers: controlOption)
        case .previousDisplay: KeyCombo(keyCode: kVK_LeftArrow, carbonModifiers: controlOptionShift)
        case .nextDisplay: KeyCombo(keyCode: kVK_RightArrow, carbonModifiers: controlOptionShift)
        }
    }
}
