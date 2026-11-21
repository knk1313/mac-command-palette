import CoreGraphics
import XCTest

final class CoordinateConverterTests: XCTestCase {
    private let h = TestDisplays.primaryHeight

    func testPrimaryScreenFrameIsSameInBothSystems() {
        let ax = CoordinateConverter.axRect(fromCocoa: TestDisplays.primaryFrame, primaryScreenHeight: h)
        XCTAssertEqual(ax, CGRect(x: 0, y: 0, width: 1440, height: 900))
    }

    func testPrimaryVisibleFrameStartsBelowMenuBar() {
        let ax = CoordinateConverter.axRect(fromCocoa: TestDisplays.primaryVisible, primaryScreenHeight: h)
        // メニューバー 25pt の下から始まり、Dock 70pt の上で終わる
        XCTAssertEqual(ax, CGRect(x: 0, y: 25, width: 1440, height: 805))
        XCTAssertEqual(ax.maxY, 900 - 70)
    }

    func testDisplayToTheRightWithDifferentResolution() {
        let ax = CoordinateConverter.axRect(fromCocoa: TestDisplays.rightFrame, primaryScreenHeight: h)
        // 下端がそろっているので、背の高い分だけ上(負の方向)に出る
        XCTAssertEqual(ax, CGRect(x: 1440, y: -180, width: 1920, height: 1080))
    }

    func testDisplayAbove() {
        let ax = CoordinateConverter.axRect(fromCocoa: TestDisplays.aboveFrame, primaryScreenHeight: h)
        XCTAssertEqual(ax, CGRect(x: -240, y: -1080, width: 1920, height: 1080))
        XCTAssertEqual(ax.maxY, 0, "上の画面の下端はメイン画面の上端に接する")
    }

    func testDisplayBelow() {
        let ax = CoordinateConverter.axRect(fromCocoa: TestDisplays.belowFrame, primaryScreenHeight: h)
        XCTAssertEqual(ax, CGRect(x: 0, y: 900, width: 1920, height: 1080))
    }

    func testDisplayToTheLeftWithVerticalOffset() {
        let ax = CoordinateConverter.axRect(fromCocoa: TestDisplays.leftFrame, primaryScreenHeight: h)
        // Cocoa の上端は -300 + 1440 = 1140。AX の上端は 900 - 1140 = -240
        XCTAssertEqual(ax, CGRect(x: -2560, y: -240, width: 2560, height: 1440))
    }

    func testRoundTripReturnsOriginal() {
        let rects = [
            TestDisplays.primaryVisible, TestDisplays.rightVisible, TestDisplays.aboveVisible,
            TestDisplays.belowFrame, TestDisplays.leftFrame,
            CGRect(x: 123.5, y: -456.25, width: 789, height: 321),
        ]
        for rect in rects {
            let ax = CoordinateConverter.axRect(fromCocoa: rect, primaryScreenHeight: h)
            XCTAssertEqual(CoordinateConverter.cocoaRect(fromAX: ax, primaryScreenHeight: h), rect)
        }
    }

    func testNegativeSizeRectIsStandardized() {
        let rect = CGRect(x: 100, y: 100, width: -50, height: -50)
        let ax = CoordinateConverter.axRect(fromCocoa: rect, primaryScreenHeight: h)
        XCTAssertEqual(ax, CGRect(x: 50, y: 800, width: 50, height: 50))
    }
}
