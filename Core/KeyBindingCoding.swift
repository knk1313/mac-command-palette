import Foundation

/// ショートカットの設定を UserDefaults に保存する形式。
///
/// `{"window.leftHalf": {"keyCode": 123, "carbonModifiers": 6144}, ...}` の JSON にする。
/// 入っていないコマンドは「ショートカットなし」として扱う。
enum KeyBindingCoding {
    /// コマンドの仕組みを入れる前の版は、点のない SnapAction の名前("leftHalf")をキーにしていた
    private static let legacyPrefix = "window."

    static func encode(_ bindings: [CommandID: KeyCombo]) -> Data? {
        let stored = Dictionary(uniqueKeysWithValues: bindings.map { ($0.key.rawValue, $0.value) })
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try? encoder.encode(stored)
    }

    /// 読めなければ nil。前の版の形式は、今の ID に読み替える。
    static func decode(_ data: Data) -> [CommandID: KeyCombo]? {
        guard let stored = try? JSONDecoder().decode([String: KeyCombo].self, from: data) else { return nil }
        var bindings: [CommandID: KeyCombo] = [:]
        for (key, combo) in stored {
            let id = key.contains(".") ? key : legacyPrefix + key
            bindings[CommandID(id)] = combo
        }
        return bindings
    }

    /// 「これまでに知っていたコマンド」の記録を入れたのと同じ版で足した、既定のショートカットを持つコマンド。
    ///
    /// 記録のない前の版で保存した設定は、これら以外のコマンドをすべて知っていたものとして扱う。
    /// 記録を入れたあとに足すコマンドは、ここに書かなくても新しいコマンドとして扱われる。
    static let addedWithKnownIDs: Set<CommandID> = ["clipboard.showHistory"]

    /// 保存したショートカットに、新しく足したコマンドの既定のショートカットを入れる。
    ///
    /// knownIDs は、これまでの起動で知っていたコマンドの ID。ここにないコマンドだけを新しいコマンドとみなす。
    /// 利用者が外したショートカットは saved に入っていないが、knownIDs に残るので戻さない。
    /// その組み合わせをほかのコマンドに使っていれば、そちらを優先して割り当てない。
    /// 戻り値の added は、今回割り当てたコマンドの ID。
    static func addingNewDefaults(
        saved: [CommandID: KeyCombo],
        defaults: [CommandID: KeyCombo],
        knownIDs: Set<CommandID>
    ) -> (bindings: [CommandID: KeyCombo], added: [CommandID]) {
        var bindings = saved
        var added: [CommandID] = []
        for (id, combo) in defaults.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
            guard !knownIDs.contains(id),
                  bindings[id] == nil,
                  !bindings.values.contains(combo)
            else { continue }
            bindings[id] = combo
            added.append(id)
        }
        return (bindings, added)
    }
}
