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
}
