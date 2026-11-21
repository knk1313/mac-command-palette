import AppKit
import Carbon.HIToolbox

/// グローバルホットキー 1 つ分のキーの組み合わせ。
struct KeyCombo: Hashable, Codable {
    /// 仮想キーコード(kVK_...)
    var keyCode: UInt32
    /// Carbon の修飾キー(controlKey、optionKey、shiftKey、cmdKey の組み合わせ)
    var carbonModifiers: UInt32

    init(keyCode: Int, carbonModifiers: Int) {
        self.keyCode = UInt32(keyCode)
        self.carbonModifiers = UInt32(carbonModifiers)
    }
}

// MARK: - 既定のショートカット

enum DefaultKeyBindings {
    private static let controlOption = controlKey | optionKey
    private static let controlOptionShift = controlKey | optionKey | shiftKey

    static let all: [SnapAction: KeyCombo] = [
        .leftHalf: KeyCombo(keyCode: kVK_LeftArrow, carbonModifiers: controlOption),
        .rightHalf: KeyCombo(keyCode: kVK_RightArrow, carbonModifiers: controlOption),
        .maximize: KeyCombo(keyCode: kVK_UpArrow, carbonModifiers: controlOption),
        .restore: KeyCombo(keyCode: kVK_DownArrow, carbonModifiers: controlOption),
        .topLeft: KeyCombo(keyCode: kVK_ANSI_U, carbonModifiers: controlOption),
        .topRight: KeyCombo(keyCode: kVK_ANSI_I, carbonModifiers: controlOption),
        .bottomLeft: KeyCombo(keyCode: kVK_ANSI_J, carbonModifiers: controlOption),
        .bottomRight: KeyCombo(keyCode: kVK_ANSI_K, carbonModifiers: controlOption),
        .center: KeyCombo(keyCode: kVK_ANSI_C, carbonModifiers: controlOption),
        .previousDisplay: KeyCombo(keyCode: kVK_LeftArrow, carbonModifiers: controlOptionShift),
        .nextDisplay: KeyCombo(keyCode: kVK_RightArrow, carbonModifiers: controlOptionShift),
    ]
}

// MARK: - キーの入力から作る

extension KeyCombo {
    /// 設定画面で押されたキーから作る。
    ///
    /// ⌃・⌥・⌘ のどれも含まない組み合わせ(文字の入力とぶつかる)と、名前の表にないキーは nil。
    init?(event: NSEvent) {
        let flags = event.modifierFlags.intersection([.control, .option, .shift, .command])
        guard !flags.subtracting(.shift).isEmpty,
              KeyNames.table[Int(event.keyCode)] != nil
        else { return nil }

        var modifiers = 0
        if flags.contains(.control) { modifiers |= controlKey }
        if flags.contains(.option) { modifiers |= optionKey }
        if flags.contains(.shift) { modifiers |= shiftKey }
        if flags.contains(.command) { modifiers |= cmdKey }
        self.init(keyCode: Int(event.keyCode), carbonModifiers: modifiers)
    }
}

// MARK: - 表示

extension KeyCombo {
    /// 「⌃⌥←」のような表示用の文字列
    var displayString: String {
        var text = ""
        if carbonModifiers & UInt32(controlKey) != 0 { text += "⌃" }
        if carbonModifiers & UInt32(optionKey) != 0 { text += "⌥" }
        if carbonModifiers & UInt32(shiftKey) != 0 { text += "⇧" }
        if carbonModifiers & UInt32(cmdKey) != 0 { text += "⌘" }
        return text + (KeyNames.table[Int(keyCode)]?.display ?? "?")
    }

    /// NSMenuItem の keyEquivalent に入れる文字列
    var menuKeyEquivalent: String {
        KeyNames.table[Int(keyCode)]?.menu ?? ""
    }

    var menuModifierMask: NSEvent.ModifierFlags {
        var flags: NSEvent.ModifierFlags = []
        if carbonModifiers & UInt32(controlKey) != 0 { flags.insert(.control) }
        if carbonModifiers & UInt32(optionKey) != 0 { flags.insert(.option) }
        if carbonModifiers & UInt32(shiftKey) != 0 { flags.insert(.shift) }
        if carbonModifiers & UInt32(cmdKey) != 0 { flags.insert(.command) }
        return flags
    }
}

/// ショートカットに使えるキーと、その表示名・メニュー用の文字。
/// キーコードはキーの物理的な位置を表すので、JIS 配列でも英字キーは同じ。
private enum KeyNames {
    static let table: [Int: (display: String, menu: String)] = {
        var table: [Int: (display: String, menu: String)] = [:]

        let characters: [(Int, String)] = [
            (kVK_ANSI_A, "a"), (kVK_ANSI_B, "b"), (kVK_ANSI_C, "c"), (kVK_ANSI_D, "d"),
            (kVK_ANSI_E, "e"), (kVK_ANSI_F, "f"), (kVK_ANSI_G, "g"), (kVK_ANSI_H, "h"),
            (kVK_ANSI_I, "i"), (kVK_ANSI_J, "j"), (kVK_ANSI_K, "k"), (kVK_ANSI_L, "l"),
            (kVK_ANSI_M, "m"), (kVK_ANSI_N, "n"), (kVK_ANSI_O, "o"), (kVK_ANSI_P, "p"),
            (kVK_ANSI_Q, "q"), (kVK_ANSI_R, "r"), (kVK_ANSI_S, "s"), (kVK_ANSI_T, "t"),
            (kVK_ANSI_U, "u"), (kVK_ANSI_V, "v"), (kVK_ANSI_W, "w"), (kVK_ANSI_X, "x"),
            (kVK_ANSI_Y, "y"), (kVK_ANSI_Z, "z"),
            (kVK_ANSI_0, "0"), (kVK_ANSI_1, "1"), (kVK_ANSI_2, "2"), (kVK_ANSI_3, "3"),
            (kVK_ANSI_4, "4"), (kVK_ANSI_5, "5"), (kVK_ANSI_6, "6"), (kVK_ANSI_7, "7"),
            (kVK_ANSI_8, "8"), (kVK_ANSI_9, "9"),
            (kVK_ANSI_Minus, "-"), (kVK_ANSI_Equal, "="), (kVK_ANSI_LeftBracket, "["),
            (kVK_ANSI_RightBracket, "]"), (kVK_ANSI_Semicolon, ";"), (kVK_ANSI_Quote, "'"),
            (kVK_ANSI_Backslash, "\\"), (kVK_ANSI_Comma, ","), (kVK_ANSI_Period, "."),
            (kVK_ANSI_Slash, "/"), (kVK_ANSI_Grave, "`"),
        ]
        for (code, character) in characters {
            table[code] = (character.uppercased(), character)
        }

        func functionKey(_ value: Int) -> String {
            UnicodeScalar(value).map { String(Character($0)) } ?? ""
        }
        let special: [(Int, String, Int)] = [
            (kVK_LeftArrow, "←", NSLeftArrowFunctionKey),
            (kVK_RightArrow, "→", NSRightArrowFunctionKey),
            (kVK_UpArrow, "↑", NSUpArrowFunctionKey),
            (kVK_DownArrow, "↓", NSDownArrowFunctionKey),
            (kVK_Home, "↖", NSHomeFunctionKey),
            (kVK_End, "↘", NSEndFunctionKey),
            (kVK_PageUp, "⇞", NSPageUpFunctionKey),
            (kVK_PageDown, "⇟", NSPageDownFunctionKey),
            (kVK_ForwardDelete, "⌦", NSDeleteFunctionKey),
            (kVK_F1, "F1", NSF1FunctionKey), (kVK_F2, "F2", NSF2FunctionKey),
            (kVK_F3, "F3", NSF3FunctionKey), (kVK_F4, "F4", NSF4FunctionKey),
            (kVK_F5, "F5", NSF5FunctionKey), (kVK_F6, "F6", NSF6FunctionKey),
            (kVK_F7, "F7", NSF7FunctionKey), (kVK_F8, "F8", NSF8FunctionKey),
            (kVK_F9, "F9", NSF9FunctionKey), (kVK_F10, "F10", NSF10FunctionKey),
            (kVK_F11, "F11", NSF11FunctionKey), (kVK_F12, "F12", NSF12FunctionKey),
        ]
        for (code, name, function) in special {
            table[code] = (name, functionKey(function))
        }

        table[kVK_Return] = ("↩", "\r")
        table[kVK_Tab] = ("⇥", "\t")
        table[kVK_Space] = ("Space", " ")
        table[kVK_Delete] = ("⌫", "\u{8}")
        return table
    }()
}
