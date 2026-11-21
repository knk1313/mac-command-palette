import CoreGraphics
import XCTest

/// 1/4・幅の切り替え・中央・ディスプレイ間の移動
final class MoreLayoutTests: XCTestCase {
    /// メイン画面の visibleFrame(AX 座標)
    private let primaryVisible = CGRect(x: 0, y: 25, width: 1440, height: 805)
    /// 右に置いた 1920×1080 の visibleFrame(AX 座標)
    private let rightVisible = CGRect(x: 1440, y: -155, width: 1920, height: 1055)

    // MARK: - 1/4

    func testQuartersWithoutGap() {
        XCTAssertEqual(LayoutCalculator.targetFrame(for: .topLeft, in: primaryVisible), CGRect(x: 0, y: 25, width: 720, height: 403))
        XCTAssertEqual(LayoutCalculator.targetFrame(for: .topRight, in: primaryVisible), CGRect(x: 720, y: 25, width: 720, height: 403))
        XCTAssertEqual(LayoutCalculator.targetFrame(for: .bottomLeft, in: primaryVisible), CGRect(x: 0, y: 428, width: 720, height: 402))
        XCTAssertEqual(LayoutCalculator.targetFrame(for: .bottomRight, in: primaryVisible), CGRect(x: 720, y: 428, width: 720, height: 402))
    }

    func testQuartersTileWithEqualGaps() throws {
        let gap: CGFloat = 10
        let topLeft = try XCTUnwrap(LayoutCalculator.targetFrame(for: .topLeft, in: primaryVisible, gap: gap))
        let topRight = try XCTUnwrap(LayoutCalculator.targetFrame(for: .topRight, in: primaryVisible, gap: gap))
        let bottomLeft = try XCTUnwrap(LayoutCalculator.targetFrame(for: .bottomLeft, in: primaryVisible, gap: gap))
        let bottomRight = try XCTUnwrap(LayoutCalculator.targetFrame(for: .bottomRight, in: primaryVisible, gap: gap))

        XCTAssertEqual(topLeft.minX - primaryVisible.minX, gap)
        XCTAssertEqual(topLeft.minY - primaryVisible.minY, gap)
        XCTAssertEqual(topRight.minX - topLeft.maxX, gap)
        XCTAssertEqual(bottomLeft.minY - topLeft.maxY, gap)
        XCTAssertEqual(primaryVisible.maxX - bottomRight.maxX, gap)
        XCTAssertEqual(primaryVisible.maxY - bottomRight.maxY, gap)
    }

    // MARK: - 幅の切り替え

    func testLeftHalfWidthCycle() {
        XCTAssertEqual(LayoutCalculator.targetFrame(for: .leftHalf, in: primaryVisible, cycleStep: 0), CGRect(x: 0, y: 25, width: 720, height: 805))
        XCTAssertEqual(LayoutCalculator.targetFrame(for: .leftHalf, in: primaryVisible, cycleStep: 1), CGRect(x: 0, y: 25, width: 480, height: 805))
        XCTAssertEqual(LayoutCalculator.targetFrame(for: .leftHalf, in: primaryVisible, cycleStep: 2), CGRect(x: 0, y: 25, width: 960, height: 805))
        XCTAssertEqual(
            LayoutCalculator.targetFrame(for: .leftHalf, in: primaryVisible, cycleStep: 3),
            LayoutCalculator.targetFrame(for: .leftHalf, in: primaryVisible, cycleStep: 0),
            "3 段階目の次は 1/2 に戻る"
        )
    }

    func testRightHalfWidthCycleStaysOnRightEdge() {
        XCTAssertEqual(LayoutCalculator.targetFrame(for: .rightHalf, in: primaryVisible, cycleStep: 1), CGRect(x: 960, y: 25, width: 480, height: 805))
        XCTAssertEqual(LayoutCalculator.targetFrame(for: .rightHalf, in: primaryVisible, cycleStep: 2), CGRect(x: 480, y: 25, width: 960, height: 805))
    }

    func testCycleStepDoesNotAffectOtherActions() {
        XCTAssertEqual(
            LayoutCalculator.targetFrame(for: .maximize, in: primaryVisible, cycleStep: 1),
            LayoutCalculator.targetFrame(for: .maximize, in: primaryVisible, cycleStep: 0)
        )
        XCTAssertEqual(
            LayoutCalculator.targetFrame(for: .topLeft, in: primaryVisible, cycleStep: 2),
            LayoutCalculator.targetFrame(for: .topLeft, in: primaryVisible, cycleStep: 0)
        )
    }

    // MARK: - 中央

    func testCenterKeepsSize() {
        let frame = LayoutCalculator.centered(CGSize(width: 800, height: 400), in: primaryVisible)
        XCTAssertEqual(frame, CGRect(x: 320, y: 228, width: 800, height: 400))
    }

    func testCenterOnDisplayWithNegativeY() {
        let frame = LayoutCalculator.centered(CGSize(width: 1000, height: 600), in: rightVisible)
        XCTAssertEqual(frame.midX, rightVisible.midX)
        XCTAssertEqual(frame.size, CGSize(width: 1000, height: 600))
        XCTAssertTrue(rightVisible.contains(frame))
    }

    func testCenterOversizedWindowAlignsTopLeft() {
        let frame = LayoutCalculator.centered(CGSize(width: 2000, height: 1000), in: primaryVisible)
        XCTAssertEqual(frame.origin, CGPoint(x: 0, y: 25))
    }

    // MARK: - ディスプレイ間の移動

    func testMoveLeftHalfToLargerDisplayStaysLeftHalf() {
        let leftHalf = CGRect(x: 0, y: 25, width: 720, height: 805)
        XCTAssertEqual(
            LayoutCalculator.move(leftHalf, from: primaryVisible, to: rightVisible),
            CGRect(x: 1440, y: -155, width: 960, height: 1055)
        )
    }

    func testMoveKeepsRelativePosition() {
        let window = CGRect(x: 360, y: 225, width: 720, height: 400)
        // x: 360 × 1920/1440 = 480、y: 200 × 1055/805 ≒ 262、高さ: 400 × 1055/805 ≒ 524
        XCTAssertEqual(
            LayoutCalculator.move(window, from: primaryVisible, to: rightVisible),
            CGRect(x: 1920, y: 107, width: 960, height: 524)
        )
    }

    func testMoveThereAndBackIsAlmostOriginal() {
        let window = CGRect(x: 123, y: 300, width: 640, height: 480)
        let there = LayoutCalculator.move(window, from: primaryVisible, to: rightVisible)
        let back = LayoutCalculator.move(there, from: rightVisible, to: primaryVisible)
        XCTAssertEqual(back.minX, window.minX, accuracy: 1)
        XCTAssertEqual(back.minY, window.minY, accuracy: 1)
        XCTAssertEqual(back.width, window.width, accuracy: 1)
        XCTAssertEqual(back.height, window.height, accuracy: 1)
    }

    func testMoveClampsWindowThatWasPartlyOffScreen() {
        let window = CGRect(x: 1200, y: 25, width: 600, height: 400) // 右に 360pt はみ出している
        let moved = LayoutCalculator.move(window, from: primaryVisible, to: rightVisible)
        XCTAssertTrue(rightVisible.contains(moved), "\(moved)")
    }

    // MARK: - 隣のディスプレイ

    private func display(_ frame: CGRect) -> DisplayArea {
        DisplayArea(frame: frame, visibleFrame: frame)
    }

    func testAdjacentDisplayFollowsLeftToRightOrder() {
        // 番号の順と、左右の並びの順がばらばらな配置
        let displays = [
            display(CGRect(x: 0, y: 0, width: 1440, height: 900)),        // 0: 真ん中
            display(CGRect(x: 1440, y: -180, width: 1920, height: 1080)), // 1: 右
            display(CGRect(x: -2560, y: -240, width: 2560, height: 1440)), // 2: 左
        ]
        XCTAssertEqual(ScreenResolver.adjacentDisplayIndex(from: 0, in: displays, direction: .next), 1)
        XCTAssertEqual(ScreenResolver.adjacentDisplayIndex(from: 0, in: displays, direction: .previous), 2)
        XCTAssertEqual(ScreenResolver.adjacentDisplayIndex(from: 1, in: displays, direction: .next), 2, "右端からは左端へ")
        XCTAssertEqual(ScreenResolver.adjacentDisplayIndex(from: 2, in: displays, direction: .previous), 1, "左端からは右端へ")
    }

    func testAdjacentDisplayWithVerticalStack() {
        let displays = [
            display(CGRect(x: 0, y: 0, width: 1440, height: 900)),
            display(CGRect(x: 0, y: -1080, width: 1920, height: 1080)), // 真上。x が同じなので上の画面が先
        ]
        XCTAssertEqual(ScreenResolver.adjacentDisplayIndex(from: 0, in: displays, direction: .next), 1)
        XCTAssertEqual(ScreenResolver.adjacentDisplayIndex(from: 1, in: displays, direction: .next), 0)
    }

    func testAdjacentDisplayWithSingleDisplayIsNil() {
        let displays = [display(CGRect(x: 0, y: 0, width: 1440, height: 900))]
        XCTAssertNil(ScreenResolver.adjacentDisplayIndex(from: 0, in: displays, direction: .next))
    }

    func testAdjacentDisplayWithInvalidIndexIsNil() {
        let displays = [display(.zero), display(CGRect(x: 100, y: 0, width: 100, height: 100))]
        XCTAssertNil(ScreenResolver.adjacentDisplayIndex(from: 5, in: displays, direction: .next))
    }
}
