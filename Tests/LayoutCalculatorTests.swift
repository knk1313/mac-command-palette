import CoreGraphics
import XCTest

final class LayoutCalculatorTests: XCTestCase {
    /// メイン画面の visibleFrame(AX 座標)
    private let primaryVisible = CGRect(x: 0, y: 25, width: 1440, height: 805)

    // MARK: - 左半分・右半分・最大化

    func testLeftHalf() {
        let frame = LayoutCalculator.targetFrame(for: .leftHalf, in: primaryVisible)
        XCTAssertEqual(frame, CGRect(x: 0, y: 25, width: 720, height: 805))
    }

    func testRightHalf() {
        let frame = LayoutCalculator.targetFrame(for: .rightHalf, in: primaryVisible)
        XCTAssertEqual(frame, CGRect(x: 720, y: 25, width: 720, height: 805))
    }

    func testMaximizeFillsVisibleFrame() {
        XCTAssertEqual(LayoutCalculator.targetFrame(for: .maximize, in: primaryVisible), primaryVisible)
    }

    func testResultStaysInsideVisibleFrame() {
        for action in SnapAction.allCases {
            for gap: CGFloat in [0, 8, 15] {
                for step in 0..<LayoutCalculator.widthCycle.count {
                    guard let frame = LayoutCalculator.targetFrame(for: action, in: primaryVisible, gap: gap, cycleStep: step) else { continue }
                    XCTAssertTrue(primaryVisible.contains(frame), "\(action) gap=\(gap) step=\(step): \(frame)")
                }
            }
        }
    }

    func testActionsWithoutFixedLayoutReturnNil() {
        for action: SnapAction in [.restore, .center, .previousDisplay, .nextDisplay] {
            XCTAssertNil(LayoutCalculator.targetFrame(for: action, in: primaryVisible), "\(action)")
        }
    }

    // MARK: - 余白

    func testGapIsEqualAtEdgesAndBetweenHalves() throws {
        let gap: CGFloat = 10
        let left = try XCTUnwrap(LayoutCalculator.targetFrame(for: .leftHalf, in: primaryVisible, gap: gap))
        let right = try XCTUnwrap(LayoutCalculator.targetFrame(for: .rightHalf, in: primaryVisible, gap: gap))

        XCTAssertEqual(left, CGRect(x: 10, y: 35, width: 705, height: 785))
        XCTAssertEqual(right, CGRect(x: 725, y: 35, width: 705, height: 785))
        XCTAssertEqual(right.minX - left.maxX, gap, "左右のウィンドウの間")
        XCTAssertEqual(primaryVisible.maxX - right.maxX, gap, "右端との間")
    }

    func testMaximizeWithGap() {
        let frame = LayoutCalculator.targetFrame(for: .maximize, in: primaryVisible, gap: 12)
        XCTAssertEqual(frame, primaryVisible.insetBy(dx: 12, dy: 12))
    }

    func testNegativeGapIsTreatedAsZero() {
        XCTAssertEqual(
            LayoutCalculator.targetFrame(for: .leftHalf, in: primaryVisible, gap: -20),
            LayoutCalculator.targetFrame(for: .leftHalf, in: primaryVisible, gap: 0)
        )
    }

    // MARK: - マルチディスプレイ

    func testRightHalfOnDisplayWithNegativeY() {
        // メイン画面の右に置いた、背の高い画面(AX 座標で y が負から始まる)
        let visible = CGRect(x: 1440, y: -180, width: 1920, height: 1055)
        let frame = LayoutCalculator.targetFrame(for: .rightHalf, in: visible)
        XCTAssertEqual(frame, CGRect(x: 2400, y: -180, width: 960, height: 1055))
    }

    func testOddWidthOnDisplayToTheLeftHasNoOverlapOrHole() throws {
        // 幅が奇数で、x が負の画面
        let visible = CGRect(x: -2561, y: -240, width: 1441, height: 1440)
        for gap: CGFloat in [0, 5, 10] {
            let left = try XCTUnwrap(LayoutCalculator.targetFrame(for: .leftHalf, in: visible, gap: gap))
            let right = try XCTUnwrap(LayoutCalculator.targetFrame(for: .rightHalf, in: visible, gap: gap))
            XCTAssertEqual(left.minX, visible.minX + gap)
            XCTAssertEqual(right.maxX, visible.maxX - gap)
            XCTAssertEqual(right.minX - left.maxX, gap, "gap=\(gap)")
            XCTAssertEqual(left.minX, left.minX.rounded(), "座標は整数")
            XCTAssertEqual(right.width, right.width.rounded(), "大きさは整数")
        }
    }

    func testEndToEndFromCocoaScreensForDisplayAbove() {
        // NSScreen の値 → AX 座標 → 今の画面 → 目標の frame、の流れを通して確かめる
        let h = TestDisplays.primaryHeight
        let displays = [
            (TestDisplays.primaryFrame, TestDisplays.primaryVisible),
            (TestDisplays.aboveFrame, TestDisplays.aboveVisible),
        ].map {
            DisplayArea(
                frame: CoordinateConverter.axRect(fromCocoa: $0.0, primaryScreenHeight: h),
                visibleFrame: CoordinateConverter.axRect(fromCocoa: $0.1, primaryScreenHeight: h)
            )
        }
        let window = CGRect(x: 100, y: -700, width: 800, height: 500)

        let index = ScreenResolver.displayIndex(for: window, in: displays)
        XCTAssertEqual(index, 1)

        let target = LayoutCalculator.targetFrame(for: .leftHalf, in: displays[1].visibleFrame)
        // 上の画面の visibleFrame(AX)は x -240、y -1055(メニューバー 25pt の下)、高さ 1055
        XCTAssertEqual(target, CGRect(x: -240, y: -1055, width: 960, height: 1055))
    }

    // MARK: - はみ出しの補正

    func testClampKeepsFrameInside() {
        let frame = CGRect(x: 100, y: 100, width: 500, height: 300)
        XCTAssertEqual(LayoutCalculator.clamp(frame, into: primaryVisible), frame)
    }

    func testClampShiftsWiderWindowBackFromRightEdge() {
        // 右半分を指定したが、最小幅 900 のため右へはみ出したウィンドウ
        let actual = CGRect(x: 720, y: 25, width: 900, height: 805)
        XCTAssertEqual(
            LayoutCalculator.clamp(actual, into: primaryVisible),
            CGRect(x: 540, y: 25, width: 900, height: 805)
        )
    }

    func testClampShiftsWindowAboveVisibleFrameDown() {
        let actual = CGRect(x: 0, y: 0, width: 400, height: 300)
        XCTAssertEqual(LayoutCalculator.clamp(actual, into: primaryVisible).minY, 25)
    }

    func testClampAlignsOversizedWindowToTopLeft() {
        let actual = CGRect(x: 300, y: 300, width: 2000, height: 1000)
        XCTAssertEqual(
            LayoutCalculator.clamp(actual, into: primaryVisible),
            CGRect(x: 0, y: 25, width: 2000, height: 1000)
        )
    }

    func testClampOnDisplayWithNegativeCoordinates() {
        let visible = CGRect(x: -2560, y: -240, width: 2560, height: 1440)
        let actual = CGRect(x: -2700, y: 1100, width: 800, height: 400)
        XCTAssertEqual(
            LayoutCalculator.clamp(actual, into: visible),
            CGRect(x: -2560, y: 800, width: 800, height: 400)
        )
    }
}
