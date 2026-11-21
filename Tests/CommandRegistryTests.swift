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
}
