import CoreGraphics
import XCTest

final class SnapHistoryTests: XCTestCase {
    private let original = CGRect(x: 200, y: 150, width: 800, height: 600)
    private let leftHalf = CGRect(x: 0, y: 25, width: 720, height: 805)

    private func record(action: SnapAction = .leftHalf, step: Int = 0, applied: CGRect? = nil) -> WindowRecord {
        WindowRecord(original: original, applied: applied ?? leftHalf, action: action, cycleStep: step)
    }

    // MARK: - 元に戻す

    func testFirstMoveSavesCurrentFrame() {
        XCTAssertEqual(SnapHistory.originalFrame(record: nil, current: original), original)
    }

    func testConsecutiveMovesKeepFirstOriginal() {
        // 左半分 → 最大化、と続けても、戻り先は左半分にする前の frame
        XCTAssertEqual(SnapHistory.originalFrame(record: record(), current: leftHalf), original)
    }

    func testManuallyMovedWindowSavesNewOriginal() {
        let moved = CGRect(x: 300, y: 300, width: 500, height: 500)
        XCTAssertEqual(SnapHistory.originalFrame(record: record(), current: moved), moved)
    }

    func testSmallDifferenceIsTreatedAsUnchanged() {
        let almost = leftHalf.offsetBy(dx: 2, dy: -2)
        XCTAssertTrue(SnapHistory.isStillApplied(record(), current: almost))
        XCTAssertFalse(SnapHistory.isStillApplied(record(), current: leftHalf.offsetBy(dx: 3, dy: 0)))
        XCTAssertFalse(SnapHistory.isStillApplied(nil, current: leftHalf))
    }

    // MARK: - 幅の切り替え

    func testFirstPressStartsAtHalf() {
        XCTAssertEqual(SnapHistory.cycleStep(for: .leftHalf, record: nil, current: original, cycleEnabled: true), 0)
    }

    func testRepeatedPressAdvancesAndWraps() {
        XCTAssertEqual(SnapHistory.cycleStep(for: .leftHalf, record: record(step: 0), current: leftHalf, cycleEnabled: true), 1)
        XCTAssertEqual(SnapHistory.cycleStep(for: .leftHalf, record: record(step: 1), current: leftHalf, cycleEnabled: true), 2)
        XCTAssertEqual(SnapHistory.cycleStep(for: .leftHalf, record: record(step: 2), current: leftHalf, cycleEnabled: true), 0)
    }

    func testDifferentDirectionStartsOver() {
        XCTAssertEqual(SnapHistory.cycleStep(for: .rightHalf, record: record(step: 1), current: leftHalf, cycleEnabled: true), 0)
    }

    func testMovedWindowStartsOver() {
        let moved = leftHalf.offsetBy(dx: 50, dy: 0)
        XCTAssertEqual(SnapHistory.cycleStep(for: .leftHalf, record: record(step: 1), current: moved, cycleEnabled: true), 0)
    }

    func testCycleDisabled() {
        XCTAssertEqual(SnapHistory.cycleStep(for: .leftHalf, record: record(step: 0), current: leftHalf, cycleEnabled: false), 0)
    }

    func testOnlyHalvesCycle() {
        let maximized = record(action: .maximize, applied: leftHalf)
        XCTAssertEqual(SnapHistory.cycleStep(for: .maximize, record: maximized, current: leftHalf, cycleEnabled: true), 0)
        let quarter = record(action: .topLeft, applied: leftHalf)
        XCTAssertEqual(SnapHistory.cycleStep(for: .topLeft, record: quarter, current: leftHalf, cycleEnabled: true), 0)
    }
}

/// 「元に戻す」で置く位置
final class RestoredFrameTests: XCTestCase {
    /// メイン画面(AX 座標)。下に Dock 70pt
    private let primary = DisplayArea(
        frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
        visibleFrame: CGRect(x: 0, y: 25, width: 1440, height: 805)
    )
    private let right = DisplayArea(
        frame: CGRect(x: 1440, y: -180, width: 1920, height: 1080),
        visibleFrame: CGRect(x: 1440, y: -155, width: 1920, height: 1055)
    )

    func testWindowInsideVisibleFrameIsRestoredAsIs() {
        let original = CGRect(x: 200, y: 150, width: 800, height: 600)
        XCTAssertEqual(SnapHistory.restoredFrame(original, displays: [primary]), original)
    }

    func testWindowBehindDockIsRestoredWithoutShifting() {
        // 下端が Dock の裏(y 830〜900)にかかっていた
        let original = CGRect(x: 100, y: 300, width: 900, height: 580)
        XCTAssertEqual(SnapHistory.restoredFrame(original, displays: [primary]), original)
    }

    func testWindowPartlyOffScreenIsRestoredWithoutShifting() {
        // 右端が画面の外に 160pt 出ていた
        let original = CGRect(x: 1000, y: 100, width: 600, height: 400)
        XCTAssertEqual(SnapHistory.restoredFrame(original, displays: [primary]), original)
    }

    func testWindowOnSecondDisplayIsRestoredAsIs() {
        let original = CGRect(x: 2000, y: -100, width: 700, height: 500)
        XCTAssertEqual(SnapHistory.restoredFrame(original, displays: [primary, right]), original)
    }

    func testWindowOnDisconnectedDisplayIsMovedIntoNearestDisplay() {
        // 右のディスプレイにあったが、そのディスプレイが外された
        let original = CGRect(x: 2000, y: -100, width: 700, height: 500)
        let restored = SnapHistory.restoredFrame(original, displays: [primary])
        XCTAssertEqual(restored.size, original.size)
        XCTAssertTrue(primary.visibleFrame.contains(restored), "\(restored)")
    }
}
