import Foundation

/// コマンドを見分ける ID。「window.leftHalf」のように、種類を点で区切って書く。
///
/// 設定のショートカットの保存キーにもなるので、一度決めた ID は変えない。
struct CommandID: RawRepresentable, Hashable, Codable, Sendable, ExpressibleByStringLiteral, CustomStringConvertible {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }

    init(_ rawValue: String) {
        self.rawValue = rawValue
    }

    init(stringLiteral value: String) {
        self.rawValue = value
    }

    var description: String { rawValue }
}

/// グローバルホットキー 1 つ分のキーの組み合わせ。
///
/// 値は Carbon の仮想キーコード(kVK_...)と修飾キー(controlKey など)。
/// 表示やキー入力からの変換は、アプリ側の KeyCombo+AppKit.swift にある。
struct KeyCombo: Hashable, Codable, Sendable {
    var keyCode: UInt32
    var carbonModifiers: UInt32

    init(keyCode: Int, carbonModifiers: Int) {
        self.keyCode = UInt32(keyCode)
        self.carbonModifiers = UInt32(carbonModifiers)
    }
}

/// 呼び出し口(ホットキー、メニューバー、将来のランチャーなど)から実行できる操作 1 つ。
struct AppCommand {
    let id: CommandID
    /// メニューや設定画面、ランチャーの一覧に出す名前
    let title: String
    /// 既定のショートカット。どのアプリを使っていても効く。利用者は設定画面で変えられる
    var defaultShortcut: KeyCombo?
    /// メニューを開いている間だけ効くショートカット(設定…の ⌘, や終了の ⌘Q)。
    /// ほかのアプリの操作は奪わない。設定画面では変えない
    var menuShortcut: KeyCombo?
    /// オンとオフを切り替えるコマンドの、今の状態。メニューのチェックに使う
    var isChecked: (@MainActor () -> Bool)?
    let perform: @MainActor () -> Void

    /// メニューの項目に表示するショートカット。
    /// 設定画面で割り当てたショートカットがあればそれを、なければメニューの中だけのショートカットを使う
    func menuDisplayShortcut(keyBindings: [CommandID: KeyCombo]) -> KeyCombo? {
        keyBindings[id] ?? menuShortcut
    }
}

/// コマンドを 1 か所に登録しておく場所。
///
/// ホットキーとメニューバーは、ここに登録された内容から作る。
/// 呼び出し口を足すときは、`commands` で一覧を取り、`run(_:)` で実行する。
/// 操作を呼び出し口へ直接つながず、必ずこの登録を通す。
@MainActor
final class CommandRegistry {
    /// 登録した順のまとまり。メニューでは、まとまりの間に区切り線を入れる
    private(set) var sections: [[AppCommand]] = []
    private var commandsByID: [CommandID: AppCommand] = [:]

    /// 登録したすべてのコマンド(登録した順)
    var commands: [AppCommand] {
        sections.flatMap { $0 }
    }

    /// コマンドのまとまりを登録する。
    ///
    /// ID が登録済みのコマンド、またはまとまりの中で重複するコマンドがあれば、まとまりごと登録せずに false を返す。
    /// 空のまとまりは、allowsEmpty が true のときだけ登録する(あとで中身を差し替えるまとまり)。
    @discardableResult
    func addSection(_ section: [AppCommand], allowsEmpty: Bool = false) -> Bool {
        guard allowsEmpty || !section.isEmpty, canRegister(section, ignoring: []) else { return false }

        sections.append(section)
        for command in section {
            commandsByID[command.id] = command
        }
        return true
    }

    /// index 番目のまとまりの中身を差し替える(利用者が足したアプリの一覧など)。空にしてもよい。
    ///
    /// ほかのまとまりと ID が重なる、またはまとまりの中で重複するときは、差し替えずに false を返す。
    @discardableResult
    func replaceSection(at index: Int, with section: [AppCommand]) -> Bool {
        guard sections.indices.contains(index) else { return false }
        let old = sections[index]
        guard canRegister(section, ignoring: Set(old.map(\.id))) else { return false }

        for command in old {
            commandsByID[command.id] = nil
        }
        sections[index] = section
        for command in section {
            commandsByID[command.id] = command
        }
        return true
    }

    /// ID がまとまりの中で重複せず、ignoring 以外の登録済みのコマンドとも重ならないか
    private func canRegister(_ section: [AppCommand], ignoring: Set<CommandID>) -> Bool {
        let ids = section.map(\.id)
        return Set(ids).count == ids.count
            && ids.allSatisfy { commandsByID[$0] == nil || ignoring.contains($0) }
    }

    func command(for id: CommandID) -> AppCommand? {
        commandsByID[id]
    }

    /// コマンドを実行する。登録されていない ID なら何もせずに false を返す。
    @discardableResult
    func run(_ id: CommandID) -> Bool {
        guard let command = commandsByID[id] else { return false }
        command.perform()
        return true
    }

    /// 各コマンドの既定のショートカット
    var defaultKeyBindings: [CommandID: KeyCombo] {
        var bindings: [CommandID: KeyCombo] = [:]
        for command in commands {
            if let shortcut = command.defaultShortcut { bindings[command.id] = shortcut }
        }
        return bindings
    }
}
