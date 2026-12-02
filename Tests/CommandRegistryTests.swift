import XCTest

@MainActor
final class CommandRegistryTests: XCTestCase {
    private let combo = KeyCombo(keyCode: 123, carbonModifiers: 6144)

    private func command(_ id: CommandID, shortcut: KeyCombo? = nil, perform: @escaping @MainActor () -> Void = {}) -> AppCommand {
        AppCommand(id: id, title: id.rawValue, defaultShortcut: shortcut, perform: perform)
    }

    func testKeepsRegistrationOrder() {
        let registry = CommandRegistry()
        registry.addSection([command("a.one"), command("a.two")])
        registry.addSection([command("b.one")])

        XCTAssertEqual(registry.sections.map { $0.map(\.id) }, [["a.one", "a.two"], ["b.one"]])
        XCTAssertEqual(registry.commands.map(\.id), ["a.one", "a.two", "b.one"])
    }

    func testRunCallsCommand() {
        let registry = CommandRegistry()
        var count = 0
        registry.addSection([command("a.one") { count += 1 }])

        XCTAssertTrue(registry.run("a.one"))
        XCTAssertTrue(registry.run("a.one"))
        XCTAssertEqual(count, 2)
    }

    func testRunUnknownIDDoesNothing() {
        let registry = CommandRegistry()
        XCTAssertFalse(registry.run("missing"))
    }

    func testDuplicateIDAcrossSectionsIsRejected() {
        let registry = CommandRegistry()
        var calledSecond = false
        XCTAssertTrue(registry.addSection([command("a.one")]))
        XCTAssertFalse(registry.addSection([command("b.one"), command("a.one") { calledSecond = true }]))

        // まとまりごと登録しないので、b.one も入らない
        XCTAssertNil(registry.command(for: "b.one"))
        XCTAssertEqual(registry.sections.count, 1)
        registry.run("a.one")
        XCTAssertFalse(calledSecond, "先に登録したコマンドが残る")
    }

    func testDuplicateIDInsideSectionIsRejected() {
        let registry = CommandRegistry()
        XCTAssertFalse(registry.addSection([command("a.one"), command("a.one")]))
        XCTAssertTrue(registry.commands.isEmpty)
    }

    func testEmptySectionIsRejected() {
        let registry = CommandRegistry()
        XCTAssertFalse(registry.addSection([]))
    }

    func testEmptySectionCanBeReserved() {
        let registry = CommandRegistry()
        XCTAssertTrue(registry.addSection([], allowsEmpty: true))
        XCTAssertEqual(registry.sections.count, 1)
        XCTAssertTrue(registry.commands.isEmpty)
    }

    func testReplaceSectionSwapsCommands() {
        let registry = CommandRegistry()
        var ran: [String] = []
        registry.addSection([command("window.one")])
        registry.addSection([command("launch.a") { ran.append("a") }])
        registry.addSection([command("app.quit")])

        XCTAssertTrue(registry.replaceSection(at: 1, with: [command("launch.b") { ran.append("b") }]))
        XCTAssertEqual(registry.commands.map(\.id), ["window.one", "launch.b", "app.quit"])
        XCTAssertFalse(registry.run("launch.a"), "差し替えて外したコマンドは実行しない")
        XCTAssertTrue(registry.run("launch.b"))
        XCTAssertEqual(ran, ["b"])
    }

    func testReplaceSectionKeepsSameID() {
        // 一覧の名前だけを変えるときのように、同じ ID のまま差し替えられる
        let registry = CommandRegistry()
        registry.addSection([command("launch.a")])
        XCTAssertTrue(registry.replaceSection(at: 0, with: [command("launch.a"), command("launch.b")]))
        XCTAssertEqual(registry.commands.map(\.id), ["launch.a", "launch.b"])
    }

    func testReplaceSectionCanEmpty() {
        let registry = CommandRegistry()
        registry.addSection([command("launch.a")])
        XCTAssertTrue(registry.replaceSection(at: 0, with: []))
        XCTAssertNil(registry.command(for: "launch.a"))
        XCTAssertEqual(registry.sections.count, 1)
    }

    func testReplaceSectionRejectsIDOfOtherSection() {
        let registry = CommandRegistry()
        registry.addSection([command("window.one")])
        registry.addSection([command("launch.a")])
        XCTAssertFalse(registry.replaceSection(at: 1, with: [command("window.one")]))
        XCTAssertFalse(registry.replaceSection(at: 1, with: [command("launch.b"), command("launch.b")]))
        XCTAssertFalse(registry.replaceSection(at: 5, with: []))
        XCTAssertEqual(registry.commands.map(\.id), ["window.one", "launch.a"], "失敗したら元のまま")
    }

    func testMenuShortcutIsNotAGlobalDefault() {
        let registry = CommandRegistry()
        let quit = AppCommand(id: "app.quit", title: "終了", menuShortcut: combo, perform: {})
        registry.addSection([quit])
        XCTAssertEqual(registry.defaultKeyBindings, [:], "メニューの中だけのショートカットは、ホットキーとして登録しない")
    }

    func testMenuDisplayPrefersAssignedShortcut() {
        let assigned = KeyCombo(keyCode: 12, carbonModifiers: 6144)
        let quit = AppCommand(id: "app.quit", title: "終了", menuShortcut: combo, perform: {})
        XCTAssertEqual(quit.menuDisplayShortcut(keyBindings: [:]), combo)
        XCTAssertEqual(quit.menuDisplayShortcut(keyBindings: ["app.quit": assigned]), assigned)
        XCTAssertNil(command("a.one").menuDisplayShortcut(keyBindings: [:]))
    }

    func testDefaultKeyBindingsCollectOnlyCommandsWithShortcut() {
        let registry = CommandRegistry()
        registry.addSection([command("a.one", shortcut: combo), command("a.two")])
        XCTAssertEqual(registry.defaultKeyBindings, ["a.one": combo])
    }
}

final class KeyBindingCodingTests: XCTestCase {
    private let left = KeyCombo(keyCode: 123, carbonModifiers: 6144)
    private let right = KeyCombo(keyCode: 124, carbonModifiers: 6144)

    func testRoundTrip() throws {
        let bindings: [CommandID: KeyCombo] = ["window.leftHalf": left, "app.quit": right]
        let data = try XCTUnwrap(KeyBindingCoding.encode(bindings))
        XCTAssertEqual(KeyBindingCoding.decode(data), bindings)
    }

    func testEmptyBindingsRoundTrip() throws {
        let data = try XCTUnwrap(KeyBindingCoding.encode([:]))
        XCTAssertEqual(KeyBindingCoding.decode(data), [:])
    }

    func testLegacyKeysAreReadAsWindowCommands() throws {
        // コマンドの仕組みを入れる前の版が保存した形式
        let legacy = #"{"leftHalf":{"keyCode":123,"carbonModifiers":6144},"app.quit":{"keyCode":124,"carbonModifiers":6144}}"#
        let decoded = KeyBindingCoding.decode(Data(legacy.utf8))
        XCTAssertEqual(decoded, ["window.leftHalf": left, "app.quit": right])
    }

    func testBrokenDataIsNil() {
        XCTAssertNil(KeyBindingCoding.decode(Data("not json".utf8)))
    }

    // MARK: - 新しいコマンドの既定のショートカット

    private let history = KeyCombo(keyCode: 4, carbonModifiers: 6144)

    func testNewCommandGetsDefault() {
        let result = KeyBindingCoding.addingNewDefaults(
            saved: ["window.leftHalf": left],
            defaults: ["window.leftHalf": left, "clipboard.showHistory": history],
            knownIDs: ["window.leftHalf"]
        )
        XCTAssertEqual(result.bindings, ["window.leftHalf": left, "clipboard.showHistory": history])
        XCTAssertEqual(result.added, ["clipboard.showHistory"])
    }

    func testRemovedShortcutOfKnownCommandStaysRemoved() {
        // 利用者が外したショートカットは、知っていたコマンドなので戻さない
        let result = KeyBindingCoding.addingNewDefaults(
            saved: [:],
            defaults: ["window.leftHalf": left],
            knownIDs: ["window.leftHalf"]
        )
        XCTAssertEqual(result.bindings, [:])
        XCTAssertEqual(result.added, [])
    }

    func testNewDefaultIsSkippedWhenComboIsTaken() {
        // 利用者が同じ組み合わせをほかのコマンドに使っていれば、そちらを優先する
        let result = KeyBindingCoding.addingNewDefaults(
            saved: ["window.leftHalf": history],
            defaults: ["clipboard.showHistory": history],
            knownIDs: ["window.leftHalf"]
        )
        XCTAssertEqual(result.bindings, ["window.leftHalf": history])
        XCTAssertEqual(result.added, [])
    }

    func testLegacySettingsTreatAddedCommandsAsNew() {
        // 記録のない前の版の設定は、addedWithKnownIDs 以外を知っていたものとして扱う
        let defaults: [CommandID: KeyCombo] = ["window.leftHalf": left, "clipboard.showHistory": history]
        let known = Set(defaults.keys).subtracting(KeyBindingCoding.addedWithKnownIDs)
        let result = KeyBindingCoding.addingNewDefaults(saved: [:], defaults: defaults, knownIDs: known)
        XCTAssertEqual(result.bindings, ["clipboard.showHistory": history])
    }
}
