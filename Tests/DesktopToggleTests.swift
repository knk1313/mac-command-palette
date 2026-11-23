import XCTest

final class DesktopToggleTests: XCTestCase {
    private func id(_ pid: Int32, launchedAt: Double? = 100) -> AppIdentity {
        AppIdentity(pid: pid, launchedAt: launchedAt)
    }

    private func app(_ pid: Int32, hidden: Bool = false) -> DesktopToggle.App {
        DesktopToggle.App(id: id(pid), isHidden: hidden)
    }

    func testHidesVisibleAppsOnFirstRun() {
        let plan = DesktopToggle.plan(apps: [app(1), app(2, hidden: true), app(3)], hiddenByUs: [])
        XCTAssertEqual(plan, .hide([id(1), id(3)]), "もともと隠れているアプリは対象にしない")
    }

    func testUnhidesOnlyAppsHiddenByUs() {
        // 2 は利用者が前から隠していたアプリ
        let apps = [app(1, hidden: true), app(2, hidden: true), app(3, hidden: true)]
        XCTAssertEqual(DesktopToggle.plan(apps: apps, hiddenByUs: [id(1), id(3)]), .unhide([id(1), id(3)]))
    }

    func testUnhidesRestWhenSomeWereShownManually() {
        // 1 は ⌘Tab で戻した
        let apps = [app(1), app(3, hidden: true)]
        XCTAssertEqual(DesktopToggle.plan(apps: apps, hiddenByUs: [id(1), id(3)]), .unhide([id(3)]))
    }

    func testHidesAgainWhenAllWereShownManually() {
        let apps = [app(1), app(3)]
        XCTAssertEqual(DesktopToggle.plan(apps: apps, hiddenByUs: [id(1), id(3)]), .hide([id(1), id(3)]))
    }

    func testIgnoresTerminatedApps() {
        // 隠したあとに 3 が終了した
        XCTAssertEqual(DesktopToggle.plan(apps: [app(1)], hiddenByUs: [id(3)]), .hide([id(1)]))
    }

    func testReusedPIDIsNotTreatedAsHiddenByUs() {
        // 再起動のあと、同じ PID を別の時刻に起動したアプリが使っている
        let reused = DesktopToggle.App(id: id(1, launchedAt: 999), isHidden: true)
        XCTAssertEqual(DesktopToggle.plan(apps: [reused, app(2)], hiddenByUs: [id(1)]), .hide([id(2)]))
    }

    func testNothingToDo() {
        XCTAssertEqual(DesktopToggle.plan(apps: [app(1, hidden: true)], hiddenByUs: []), .none)
        XCTAssertEqual(DesktopToggle.plan(apps: [], hiddenByUs: []), .none)
    }

    func testStateRoundTrip() throws {
        let state = DesktopToggleState(hidden: [id(1), id(2, launchedAt: nil)], frontmost: id(1))
        let data = try XCTUnwrap(DesktopToggleState.encode(state))
        XCTAssertEqual(DesktopToggleState.decode(data), state)
    }

    func testEmptyStateRoundTrip() throws {
        let data = try XCTUnwrap(DesktopToggleState.encode(DesktopToggleState()))
        XCTAssertEqual(DesktopToggleState.decode(data), DesktopToggleState())
    }

    func testBrokenStateIsNil() {
        XCTAssertNil(DesktopToggleState.decode(Data("not json".utf8)))
    }
}
