import CoreGraphics
import XCTest

final class ScreenResolverTests: XCTestCase {
    /// Cocoa 座標の配置を AX 座標の DisplayArea に直す
    private func displays(_ frames: [CGRect]) -> [DisplayArea] {
        frames.map {
            let ax = CoordinateConverter.axRect(fromCocoa: $0, primaryScreenHeight: TestDisplays.primaryHeight)
            return DisplayArea(frame: ax, visibleFrame: ax)
        }
    }

    func testNoDisplaysReturnsNil() {
        XCTAssertNil(ScreenResolver.displayIndex(for: CGRect(x: 0, y: 0, width: 100, height: 100), in: []))
    }

    func testWindowOnPrimary() {
        let d = displays([TestDisplays.primaryFrame, TestDisplays.rightFrame])
        XCTAssertEqual(ScreenResolver.displayIndex(for: CGRect(x: 100, y: 100, width: 600, height: 400), in: d), 0)
    }

    func testCenterDecidesEvenWhenWindowSpansTwoDisplays() {
        let d = displays([TestDisplays.primaryFrame, TestDisplays.rightFrame])
        // x: 1000〜2000。中心 1500 は右の画面にある
        XCTAssertEqual(ScreenResolver.displayIndex(for: CGRect(x: 1000, y: 100, width: 1000, height: 400), in: d), 1)
        // x: 900〜1900。中心 1400 はメイン画面にある
        XCTAssertEqual(ScreenResolver.displayIndex(for: CGRect(x: 900, y: 100, width: 1000, height: 400), in: d), 0)
    }

    func testCenterExactlyOnBoundaryBelongsToRightDisplay() {
        let d = displays([TestDisplays.primaryFrame, TestDisplays.rightFrame])
        // 中心 x = 1440 は右の画面の左端(CGRect.contains は minX を含み maxX を含まない)
        XCTAssertEqual(ScreenResolver.displayIndex(for: CGRect(x: 1240, y: 100, width: 400, height: 400), in: d), 1)
    }

    func testWindowOnDisplayAbove() {
        let d = displays([TestDisplays.primaryFrame, TestDisplays.aboveFrame])
        // AX 座標で上の画面は y が負
        XCTAssertEqual(ScreenResolver.displayIndex(for: CGRect(x: 0, y: -800, width: 800, height: 600), in: d), 1)
    }

    func testWindowOnDisplayBelow() {
        let d = displays([TestDisplays.primaryFrame, TestDisplays.belowFrame])
        XCTAssertEqual(ScreenResolver.displayIndex(for: CGRect(x: 200, y: 1200, width: 800, height: 600), in: d), 1)
    }

    func testWindowOnLargerDisplayToTheLeft() {
        let d = displays([TestDisplays.primaryFrame, TestDisplays.leftFrame])
        XCTAssertEqual(ScreenResolver.displayIndex(for: CGRect(x: -1500, y: 0, width: 800, height: 600), in: d), 1)
    }

    func testCenterInGapFallsBackToLargestOverlap() {
        // メイン画面(AX: y 0〜900)と右の画面(AX: y -180〜900)の下の、どちらにもない場所に中心がある
        let d = displays([TestDisplays.primaryFrame, TestDisplays.rightFrame])
        let window = CGRect(x: 1300, y: 800, width: 400, height: 300) // 中心 (1500, 950)
        // 重なり: メイン 140×100、右 260×100
        XCTAssertEqual(ScreenResolver.displayIndex(for: window, in: d), 1)
    }

    func testWindowOutsideAllDisplaysFallsBackToNearest() {
        let d = displays([TestDisplays.primaryFrame, TestDisplays.rightFrame])
        XCTAssertEqual(ScreenResolver.displayIndex(for: CGRect(x: 5000, y: 0, width: 100, height: 100), in: d), 1)
        XCTAssertEqual(ScreenResolver.displayIndex(for: CGRect(x: -900, y: 300, width: 100, height: 100), in: d), 0)
    }
}
