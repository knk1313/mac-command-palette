import Combine
import Foundation

/// UserDefaults に保存する設定。
@MainActor
final class AppSettings: ObservableObject {
    private enum Key {
        static let keyBindings = "keyBindings"
        static let gap = "gap"
        static let cycleWidths = "cycleWidths"
    }

    static let gapRange = 0...100

    /// コマンドごとのショートカット。入っていないコマンドはショートカットなし
    @Published private(set) var keyBindings: [CommandID: KeyCombo] {
        didSet {
            if let data = KeyBindingCoding.encode(keyBindings) {
                defaults.set(data, forKey: Key.keyBindings)
            }
            onKeyBindingsChange?()
        }
    }

    /// ウィンドウ間の余白(px)
    @Published var gap: Int {
        didSet {
            let clamped = min(max(gap, Self.gapRange.lowerBound), Self.gapRange.upperBound)
            if gap != clamped { gap = clamped }
            defaults.set(gap, forKey: Key.gap)
        }
    }

    /// 同じ方向を続けて押したときに幅を切り替えるか
    @Published var cycleWidths: Bool {
        didSet { defaults.set(cycleWidths, forKey: Key.cycleWidths) }
    }

    /// 登録できなかったショートカット(保存しない)
    @Published var unavailableCommands: Set<CommandID> = []

    var onKeyBindingsChange: (() -> Void)?

    private let defaults: UserDefaults
    private let defaultKeyBindings: [CommandID: KeyCombo]

    /// defaultKeyBindings は、コマンドの登録から作った既定のショートカット
    init(defaultKeyBindings: [CommandID: KeyCombo], defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.defaultKeyBindings = defaultKeyBindings
        defaults.register(defaults: [Key.gap: 0, Key.cycleWidths: true])

        gap = defaults.integer(forKey: Key.gap)
        cycleWidths = defaults.bool(forKey: Key.cycleWidths)
        keyBindings = defaults.data(forKey: Key.keyBindings).flatMap(KeyBindingCoding.decode) ?? defaultKeyBindings
    }

    /// ショートカットを設定する。同じ組み合わせがほかのコマンドに割り当てられていれば、そちらを外す。
    func setKeyCombo(_ combo: KeyCombo?, for id: CommandID) {
        var bindings = keyBindings
        if let combo {
            for (other, existing) in bindings where other != id && existing == combo {
                bindings[other] = nil
            }
        }
        bindings[id] = combo
        keyBindings = bindings
    }

    func resetKeyBindings() {
        keyBindings = defaultKeyBindings
    }
}
