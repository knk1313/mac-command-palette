import XCTest

@MainActor
final class ShortcutRecordingTests: XCTestCase {
    private let leaveApp = Notification.Name("test.leaveApp")
    private let left: CommandID = "window.leftHalf"
    private let right: CommandID = "window.rightHalf"

    /// 入力を待ったままほかのアプリへ移ると、止めたホットキーが戻らず、どのショートカットも効かなくなっていた
    func testLeavingTheAppStopsRecordingAndResumesHotKeys() {
        let center = NotificationCenter()
        var changes: [Bool] = []
        var cleanUpCount = 0
        let recording = ShortcutRecording(stopOn: leaveApp, center: center) { changes.append($0) }

        recording.start(left) { cleanUpCount += 1 }
        XCTAssertEqual(recording.commandID, left)
        XCTAssertEqual(changes, [true])

        center.post(name: leaveApp, object: nil)
        XCTAssertNil(recording.commandID)
        XCTAssertEqual(changes, [true, false])
        XCTAssertEqual(cleanUpCount, 1)
    }

    func testLeavingTheAppWithoutRecordingDoesNothing() {
        let center = NotificationCenter()
        var changes: [Bool] = []
        let recording = ShortcutRecording(stopOn: leaveApp, center: center) { changes.append($0) }

        center.post(name: leaveApp, object: nil)
        recording.stop()
        XCTAssertNil(recording.commandID)
        XCTAssertEqual(changes, [])
    }

    func testStartingAnotherCommandCleansUpThePreviousOne() {
        var changes: [Bool] = []
        var cleaned: [String] = []
        let recording = ShortcutRecording(stopOn: leaveApp, center: NotificationCenter()) { changes.append($0) }

        recording.start(left) { cleaned.append("left") }
        recording.start(right) { cleaned.append("right") }
        XCTAssertEqual(recording.commandID, right)
        XCTAssertEqual(cleaned, ["left"])

        recording.stop()
        XCTAssertEqual(cleaned, ["left", "right"])
        XCTAssertEqual(changes, [true, false, true, false])
    }
}
