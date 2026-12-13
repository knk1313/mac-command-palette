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

    // MARK: - 画面を移すときに保つ配置

    func testMatchingLayoutFindsMaximizedWithGap() throws {
        let maximized = try XCTUnwrap(LayoutCalculator.targetFrame(for: .maximize, in: primaryVisible, gap: 10))
        XCTAssertEqual(
            LayoutCalculator.matchingLayout(of: maximized, in: primaryVisible, gaps: [10, 0], tolerance: 2),
            SnapLayout(action: .maximize)
        )
    }

    func testMatchingLayoutFindsWidthCycleStep() throws {
        let third = try XCTUnwrap(LayoutCalculator.targetFrame(for: .rightHalf, in: primaryVisible, cycleStep: 1))
        XCTAssertEqual(
            LayoutCalculator.matchingLayout(of: third, in: primaryVisible, gaps: [10, 0], tolerance: 2),
            SnapLayout(action: .rightHalf, cycleStep: 1),
            "余白 10 で一致しなければ、余白 0 で試す"
        )
    }

    func testMatchingLayoutIgnoresFreeWindow() {
        let window = CGRect(x: 123, y: 300, width: 640, height: 480)
        XCTAssertNil(LayoutCalculator.matchingLayout(of: window, in: primaryVisible, gaps: [0], tolerance: SnapHistory.layoutMatchTolerance))
    }

    func testLayoutToKeepFindsRoundedWindowWithoutRecord() {
        // 文字の幅と行の高さで丸めるアプリ。アプリを起動し直して記録がなくても、最大化とみなす
        let rounded = CGRect(x: 10, y: 35, width: 1406, height: 768)
        XCTAssertEqual(
            SnapHistory.layoutToKeep(record: nil, current: rounded, visibleFrame: primaryVisible, gap: 10),
            SnapLayout(action: .maximize)
        )
    }

    func testLayoutToKeepFindsNearlyFullWindowWithOtherGap() {
        // 余白 0 の設定で、手で上下左右に少しずつ余白を残して広げたウィンドウ
        let nearlyFull = CGRect(x: 12, y: 40, width: 1410, height: 775)
        XCTAssertEqual(
            SnapHistory.layoutToKeep(record: nil, current: nearlyFull, visibleFrame: primaryVisible, gap: 0),
            SnapLayout(action: .maximize)
        )
    }

    func testMatchingLayoutPicksClosestLayout() {
        // 左半分(幅 720)に近い幅 700 のウィンドウは、最大化や 1/3 ではなく左半分
        let window = CGRect(x: 0, y: 25, width: 700, height: 805)
        XCTAssertEqual(
            LayoutCalculator.matchingLayout(of: window, in: primaryVisible, gaps: [0], tolerance: SnapHistory.layoutMatchTolerance),
            SnapLayout(action: .leftHalf)
        )
    }

    func testLayoutToKeepFollowsKeptLayoutAcrossRepeatedMoves() {
        // 画面を移したあとの記録。押した操作は nextDisplay で、保った配置は別の欄に持つ
        let applied = CGRect(x: 0, y: 25, width: 480, height: 805)
        let record = WindowRecord(
            undoStack: [], applied: applied, action: .nextDisplay, cycleStep: 0,
            layout: SnapLayout(action: .leftHalf, cycleStep: 1)
        )
        XCTAssertEqual(
            SnapHistory.layoutToKeep(record: record, current: applied, visibleFrame: primaryVisible, gap: 0),
            SnapLayout(action: .leftHalf, cycleStep: 1)
        )
    }

    func testPressingHalfAfterDisplayMoveStartsAtHalfAndPushesUndo() {
        // 左半分のまま画面を移した直後に左半分を押すと、1/3 に進まず 1/2 になり、移した後の位置を戻り先に積む
        let applied = CGRect(x: 1440, y: -155, width: 960, height: 1055)
        let record = WindowRecord(
            undoStack: [CGRect(x: 100, y: 100, width: 600, height: 400)], applied: applied, action: .nextDisplay, cycleStep: 0,
            layout: SnapLayout(action: .leftHalf)
        )
        XCTAssertEqual(SnapHistory.cycleStep(for: .leftHalf, record: record, current: applied, cycleEnabled: true), 0)
        XCTAssertEqual(SnapHistory.undoStack(record: record, current: applied, action: .leftHalf).last, applied)
    }

    func testLayoutToKeepIgnoresRecordAfterUserMovedWindow() {
        let record = WindowRecord(undoStack: [], applied: CGRect(x: 0, y: 25, width: 720, height: 805), action: .leftHalf, cycleStep: 0)
        let moved = CGRect(x: 200, y: 100, width: 720, height: 600)
        XCTAssertNil(SnapHistory.layoutToKeep(record: record, current: moved, visibleFrame: primaryVisible, gap: 0))
    }

    func testMaximizedWithGapKeepsExactGapOnLargerDisplay() throws {
        // 比率で移すと、余白 10 が 1920/1440 倍の約 13 になってしまう
        let gap: CGFloat = 10
        let maximized = try XCTUnwrap(LayoutCalculator.targetFrame(for: .maximize, in: primaryVisible, gap: gap))
        let layout = try XCTUnwrap(SnapHistory.layoutToKeep(record: nil, current: maximized, visibleFrame: primaryVisible, gap: gap))
        let moved = try XCTUnwrap(LayoutCalculator.targetFrame(for: layout.action, in: rightVisible, gap: gap, cycleStep: layout.cycleStep))
        XCTAssertEqual(moved, rightVisible.insetBy(dx: gap, dy: gap))
    }

    func testLayoutToKeepRecognizesWindowExtendingBehindDockAsMaximized() {
        // Dock の高さ(57pt)だけ visibleFrame の下端より広がった最大化ウィンドウ
        let builtInVisible = CGRect(x: 0, y: 33, width: 1512, height: 892)
        let behindDock = CGRect(x: 0, y: 33, width: 1512, height: 949)
        XCTAssertEqual(
            SnapHistory.layoutToKeep(record: nil, current: behindDock, visibleFrame: builtInVisible, gap: 0),
            SnapLayout(action: .maximize)
        )
    }

    // MARK: - ディスプレイ間の AX 反映手順

    func testFrameApplierRetriesSizeWhenFirstMoveClampsPositionAtDisplaySeam() {
        // 手元の画面(0, 33, 1512, 892)から上側の大きい画面(-170, -1080, 1920, 1080)へ移す状況。
        // 1 回目の setPosition で x が 0 に止められ、その位置からの setSize が幅 1750 に制限される挙動を再現する
        let upperDisplay = CGRect(x: -170, y: -1080, width: 1920, height: 1080)
        var current = CGRect(x: 0, y: 33, width: 1512, height: 892)
        var positionCalls = 0

        let actual = FrameApplier.apply(
            target: upperDisplay,
            keepingInside: upperDisplay,
            readFrame: { current },
            setPosition: { point in
                positionCalls += 1
                if positionCalls == 1 {
                    // 1 回目だけ手元画面の左端 x = 0 で止められる
                    current.origin = CGPoint(x: max(0, point.x), y: point.y)
                } else {
                    current.origin = point
                }
            },
            setSize: { size in
                // 現在の origin から上側画面の右端(1750)までに制限される
                let maxWidth = upperDisplay.maxX - current.minX
                let maxHeight = upperDisplay.maxY - current.minY
                current.size = CGSize(width: min(size.width, maxWidth), height: min(size.height, maxHeight))
            }
        )

        XCTAssertEqual(actual, upperDisplay)
    }

    func testFrameApplierRetriesSizeWhenAppClampsToSourceDisplayOnFirstResize() {
        // 移動直後の 1 回目の setSize だけ元の画面の大きさ(1512×892)に制限されるアプリを再現する
        let upperDisplay = CGRect(x: -170, y: -1080, width: 1920, height: 1080)
        var current = CGRect(x: 0, y: 33, width: 1512, height: 892)
        var sizeCalls = 0

        let actual = FrameApplier.apply(
            target: upperDisplay,
            keepingInside: upperDisplay,
            readFrame: { current },
            setPosition: { point in
                current.origin = point
            },
            setSize: { size in
                sizeCalls += 1
                if sizeCalls == 1 {
                    current.size = CGSize(width: min(size.width, 1512), height: min(size.height, 892))
                } else {
                    current.size = size
                }
            }
        )

        XCTAssertEqual(actual, upperDisplay)
        XCTAssertEqual(sizeCalls, 2)
    }

    func testFrameApplierShrinksBeforeMovingToSmallerDisplay() {
        // 大きい画面(1920×1080)から小さい画面(1512×892)へ移すとき、
        // 縮める前に位置を変えようとすると移動が拒否される挙動を再現する
        let smallerDisplay = CGRect(x: 0, y: 33, width: 1512, height: 892)
        var current = CGRect(x: -170, y: -1080, width: 1920, height: 1080)

        let actual = FrameApplier.apply(
            target: smallerDisplay,
            keepingInside: smallerDisplay,
            readFrame: { current },
            setPosition: { point in
                // 移動先に収まる大きさになるまで位置を受け付けない
                guard current.width <= smallerDisplay.width, current.height <= smallerDisplay.height else { return }
                current.origin = point
            },
            setSize: { size in
                current.size = size
            }
        )

        XCTAssertEqual(actual, smallerDisplay)
    }

    func testFrameApplierClampsMinimumSizeWindowInsideBounds() {
        let bounds = CGRect(x: 0, y: 33, width: 1512, height: 892)
        let target = CGRect(x: 1000, y: 33, width: 512, height: 892)
        var current = CGRect(x: 0, y: 33, width: 800, height: 600)

        let actual = FrameApplier.apply(
            target: target,
            keepingInside: bounds,
            readFrame: { current },
            setPosition: { point in current.origin = point },
            setSize: { size in
                // 最小幅 700 のウィンドウ
                current.size = CGSize(width: max(size.width, 700), height: size.height)
            }
        )

        XCTAssertEqual(actual, CGRect(x: 812, y: 33, width: 700, height: 892))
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
