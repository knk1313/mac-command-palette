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

    /// 操作ごとのショートカット。入っていない操作はショートカットなし
    @Published private(set) var keyBindings: [SnapAction: KeyCombo] {
        didSet {
            saveKeyBindings()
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
    @Published var unavailableActions: Set<SnapAction> = []

    var onKeyBindingsChange: (() -> Void)?

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [Key.gap: 0, Key.cycleWidths: true])

        gap = defaults.integer(forKey: Key.gap)
        cycleWidths = defaults.bool(forKey: Key.cycleWidths)
        keyBindings = Self.loadKeyBindings(from: defaults) ?? DefaultKeyBindings.all
    }

    /// ショートカットを設定する。同じ組み合わせがほかの操作に割り当てられていれば、そちらを外す。
    func setKeyCombo(_ combo: KeyCombo?, for action: SnapAction) {
        var bindings = keyBindings
        if let combo {
            for (other, existing) in bindings where other != action && existing == combo {
                bindings[other] = nil
            }
        }
        bindings[action] = combo
        keyBindings = bindings
    }

    func resetKeyBindings() {
        keyBindings = DefaultKeyBindings.all
    }

    // MARK: - 保存と読み込み

    private func saveKeyBindings() {
        let stored = Dictionary(uniqueKeysWithValues: keyBindings.map { ($0.key.rawValue, $0.value) })
        if let data = try? JSONEncoder().encode(stored) {
            defaults.set(data, forKey: Key.keyBindings)
        }
    }

    private static func loadKeyBindings(from defaults: UserDefaults) -> [SnapAction: KeyCombo]? {
        guard let data = defaults.data(forKey: Key.keyBindings),
              let stored = try? JSONDecoder().decode([String: KeyCombo].self, from: data)
        else { return nil }
        var bindings: [SnapAction: KeyCombo] = [:]
        for (raw, combo) in stored {
            if let action = SnapAction(rawValue: raw) { bindings[action] = combo }
        }
        return bindings
    }
}
