import Combine
import Foundation

/// UserDefaults に保存する設定。
@MainActor
final class AppSettings: ObservableObject {
    private enum Key {
        static let keyBindings = "keyBindings"
        static let gap = "gap"
        static let cycleWidths = "cycleWidths"
        /// これまでの起動で知っていた、既定のショートカットを持つコマンドの ID(アプリの呼び出しを除く)
        static let knownCommandIDs = "knownCommandIDs"
        static let clipboardHistoryEnabled = "clipboardHistoryEnabled"
        static let clipboardRetention = "clipboardRetention"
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

    /// コピーした内容を履歴に記録するか
    @Published var clipboardHistoryEnabled: Bool {
        didSet {
            defaults.set(clipboardHistoryEnabled, forKey: Key.clipboardHistoryEnabled)
            onClipboardHistoryChange?()
        }
    }

    /// クリップボードの履歴を残す期間
    @Published var clipboardRetention: ClipboardRetention {
        didSet {
            defaults.set(clipboardRetention.rawValue, forKey: Key.clipboardRetention)
            onClipboardHistoryChange?()
        }
    }

    /// 登録できなかったショートカット(保存しない)
    @Published var unavailableCommands: Set<CommandID> = []

    var onKeyBindingsChange: (() -> Void)?
    var onClipboardHistoryChange: (() -> Void)?

    private let defaults: UserDefaults
    private let defaultKeyBindings: [CommandID: KeyCombo]

    /// defaultKeyBindings は、コマンドの登録から作った既定のショートカット
    init(defaultKeyBindings: [CommandID: KeyCombo], defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.defaultKeyBindings = defaultKeyBindings
        defaults.register(defaults: [
            Key.gap: 0,
            Key.cycleWidths: true,
            Key.clipboardHistoryEnabled: true,
            Key.clipboardRetention: ClipboardRetention.week.rawValue,
        ])

        gap = defaults.integer(forKey: Key.gap)
        cycleWidths = defaults.bool(forKey: Key.cycleWidths)
        clipboardHistoryEnabled = defaults.bool(forKey: Key.clipboardHistoryEnabled)
        clipboardRetention = defaults.string(forKey: Key.clipboardRetention).flatMap(ClipboardRetention.init(rawValue:)) ?? .week

        // アプリの呼び出しの既定のショートカットは、LaunchItemStore の一覧と一緒に AppDelegate で割り当てる
        let commandDefaults = defaultKeyBindings.filter { !LaunchItemList.isLaunchCommand($0.key) }
        let commandIDs = Set(commandDefaults.keys)
        if let saved = defaults.data(forKey: Key.keyBindings).flatMap(KeyBindingCoding.decode) {
            // 記録のない前の版の設定は、この版で足したコマンド以外をすべて知っていたものとして扱う
            let known = defaults.stringArray(forKey: Key.knownCommandIDs).map { Set($0.map(CommandID.init(rawValue:))) }
                ?? commandIDs.subtracting(KeyBindingCoding.addedWithKnownIDs)
            let merged = KeyBindingCoding.addingNewDefaults(saved: saved, defaults: commandDefaults, knownIDs: known)
            keyBindings = merged.bindings
            // init の中では didSet が呼ばれないので、足したときは自分で保存する
            if !merged.added.isEmpty, let data = KeyBindingCoding.encode(merged.bindings) {
                defaults.set(data, forKey: Key.keyBindings)
            }
            defaults.set(known.union(commandIDs).map(\.rawValue).sorted(), forKey: Key.knownCommandIDs)
        } else {
            keyBindings = defaultKeyBindings
            defaults.set(commandIDs.map(\.rawValue).sorted(), forKey: Key.knownCommandIDs)
        }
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
