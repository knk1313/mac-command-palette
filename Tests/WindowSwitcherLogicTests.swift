import CoreGraphics
import XCTest

final class WindowSwitcherLogicTests: XCTestCase {
    private let ownPID: Int32 = 99
    private let apps: Set<Int32> = [1, 2, 3]

    private func window(
        _ id: UInt32,
        pid: Int32 = 1,
        title: String = "",
        frame: CGRect = CGRect(x: 0, y: 0, width: 800, height: 600),
        layer: Int = 0,
        alpha: Double = 1,
        onScreen: Bool = true
    ) -> SwitcherWindowInfo {
        SwitcherWindowInfo(windowID: id, pid: pid, title: title, frame: frame, layer: layer, alpha: alpha, isOnScreen: onScreen)
    }

    // MARK: - 候補の選び方

    func testKeepsFrontToBackOrderOfVisibleWindows() {
        let result = WindowSwitcherLogic.candidates(
            from: [window(10), window(11, pid: 2), window(12)],
            regularApps: apps, excluding: ownPID
        )
        XCTAssertEqual(result.map(\.windowID), [10, 11, 12])
    }

    func testMultipleWindowsOfSameAppAreSeparateCandidates() {
        let result = WindowSwitcherLogic.candidates(
            from: [window(10, pid: 1, title: "a"), window(11, pid: 1, title: "b")],
            regularApps: apps, excluding: ownPID
        )
        XCTAssertEqual(result.count, 2)
    }

    func testExcludesNonNormalLayersTransparentAndTinyWindows() {
        let result = WindowSwitcherLogic.candidates(
            from: [
                window(1, layer: 25),
                window(2, alpha: 0),
                window(3, frame: CGRect(x: 0, y: 0, width: 99, height: 600)),
                window(4, frame: CGRect(x: 0, y: 0, width: 800, height: 59)),
                window(5),
            ],
            regularApps: apps, excluding: ownPID
        )
        XCTAssertEqual(result.map(\.windowID), [5])
    }

    func testExcludesOwnAndNonRegularApps() {
        let result = WindowSwitcherLogic.candidates(
            from: [window(1, pid: ownPID), window(2, pid: 42), window(3, pid: 3)],
            regularApps: apps.union([ownPID]), excluding: ownPID
        )
        XCTAssertEqual(result.map(\.windowID), [3])
    }

    func testOffscreenWindowsNeedTitleAndComeAfterVisibleOnes() {
        let result = WindowSwitcherLogic.candidates(
            from: [
                window(1, title: "別のデスクトップ", onScreen: false),
                window(2, title: "", onScreen: false),
                window(3, title: "   ", onScreen: false),
                window(4),
            ],
            regularApps: apps, excluding: ownPID
        )
        XCTAssertEqual(result.map(\.windowID), [4, 1])
    }

    func testFrontmostAppWindowMovesToFront() {
        // 前面のアプリ(pid 2)のウィンドウが、重なり順では 2 番目にある
        let result = WindowSwitcherLogic.candidates(
            from: [window(1, pid: 1), window(2, pid: 2), window(3, pid: 2), window(4, pid: 3)],
            regularApps: apps, excluding: ownPID, frontmostPID: 2
        )
        // pid 2 のいちばん手前のウィンドウだけを先頭に移し、ほかの順は変えない
        XCTAssertEqual(result.map(\.windowID), [2, 1, 3, 4])
    }

    func testFrontmostAppWithoutVisibleWindowKeepsOrder() {
        let result = WindowSwitcherLogic.candidates(
            from: [window(1, pid: 1), window(2, pid: 2, title: "別のデスクトップ", onScreen: false)],
            regularApps: apps, excluding: ownPID, frontmostPID: 2
        )
        XCTAssertEqual(result.map(\.windowID), [1, 2])
    }

    func testDuplicateWindowIDsAppearOnce() {
        let result = WindowSwitcherLogic.candidates(
            from: [window(7), window(7)],
            regularApps: apps, excluding: ownPID
        )
        XCTAssertEqual(result.map(\.windowID), [7])
    }

    // MARK: - 使った順

    func testRecentlyUsedOrderBeatsStackingOrder() {
        var recency = WindowRecency()
        // 起動したときの重なり順は 1, 2, 3。そのあと 3(ほかのデスクトップ)、2、1 の順に使った
        recency.append(unknown: [1, 2, 3])
        recency.touch(3)
        recency.touch(2)
        recency.touch(1)
        let result = WindowSwitcherLogic.candidates(
            from: [window(1), window(2, pid: 2), window(3, pid: 3, title: "別のデスクトップ", onScreen: false)],
            regularApps: apps, excluding: ownPID, frontmostPID: 1, recency: recency
        )
        // 見えていないウィンドウも、1 つ前に使っていれば 3 番目ではなく使った順の位置に来る
        XCTAssertEqual(result.map(\.windowID), [1, 2, 3])
        recency.touch(3)
        recency.touch(1)
        let reordered = WindowSwitcherLogic.candidates(
            from: [window(1), window(2, pid: 2), window(3, pid: 3, title: "別のデスクトップ", onScreen: false)],
            regularApps: apps, excluding: ownPID, frontmostPID: 1, recency: recency
        )
        XCTAssertEqual(reordered.map(\.windowID), [1, 3, 2])
    }

    func testUnrecordedWindowsFollowInStackingOrder() {
        var recency = WindowRecency()
        recency.touch(5)
        let result = WindowSwitcherLogic.candidates(
            from: [window(4, title: "b", onScreen: false), window(6), window(5)],
            regularApps: apps, excluding: ownPID, recency: recency
        )
        XCTAssertEqual(result.map(\.windowID), [5, 6, 4])
    }

    func testRecencyTouchPruneAndAppend() {
        var recency = WindowRecency()
        recency.append(unknown: [1, 2, 3])
        recency.touch(3)
        XCTAssertEqual(recency.order, [3, 1, 2])
        recency.append(unknown: [2, 4])
        XCTAssertEqual(recency.order, [3, 1, 2, 4])
        recency.prune(keeping: [1, 4])
        XCTAssertEqual(recency.order, [1, 4])
    }

    // MARK: - 選ぶ番号

    func testInitialSelectionIsPreviousWindow() {
        XCTAssertEqual(WindowSwitcherLogic.initialSelection(count: 0), 0)
        XCTAssertEqual(WindowSwitcherLogic.initialSelection(count: 1), 0)
        XCTAssertEqual(WindowSwitcherLogic.initialSelection(count: 5), 1)
    }

    func testStepWrapsBothWays() {
        XCTAssertEqual(WindowSwitcherLogic.step(from: 1, count: 3, backward: false), 2)
        XCTAssertEqual(WindowSwitcherLogic.step(from: 2, count: 3, backward: false), 0)
        XCTAssertEqual(WindowSwitcherLogic.step(from: 0, count: 3, backward: true), 2)
        XCTAssertEqual(WindowSwitcherLogic.step(from: 2, count: 3, backward: true), 1)
        XCTAssertEqual(WindowSwitcherLogic.step(from: 0, count: 0, backward: false), 0)
        // 範囲外の番号から進めても範囲に収まる
        XCTAssertEqual(WindowSwitcherLogic.step(from: 9, count: 3, backward: false), 0)
    }

    func testMoveByRowsStaysInsideList() {
        // 7 件を 4 列で並べる: 0 1 2 3 / 4 5 6
        XCTAssertEqual(WindowSwitcherLogic.move(from: 1, count: 7, columns: 4, rows: 1), 5)
        XCTAssertEqual(WindowSwitcherLogic.move(from: 3, count: 7, columns: 4, rows: 1), 3)
        XCTAssertEqual(WindowSwitcherLogic.move(from: 5, count: 7, columns: 4, rows: -1), 1)
        XCTAssertEqual(WindowSwitcherLogic.move(from: 1, count: 7, columns: 4, rows: -1), 1)
    }

    // MARK: - AX のウィンドウとの照らし合わせ

    /// 最大化した Chrome のウィンドウ 2 枚。位置では見分けられず、AX のタイトルには CGWindowList にない語が付く
    private let overlappingFrame = CGRect(x: 0, y: 25, width: 1440, height: 875)

    func testMatchPicksSameWindowNumberAmongOverlappingWindows() {
        let candidates: [(windowID: UInt32?, title: String, frame: CGRect?)] = [
            (11, "受信トレイ - Google Chrome", overlappingFrame),
            (12, "カレンダー - Google Chrome", overlappingFrame),
        ]
        XCTAssertEqual(WindowSwitcherLogic.matchIndex(windowID: 12, title: "カレンダー", frame: overlappingFrame, in: candidates), 1)
        XCTAssertEqual(WindowSwitcherLogic.matchIndex(windowID: 11, title: "受信トレイ", frame: overlappingFrame, in: candidates), 0)
        // 画面収録の許可がなく、CGWindowList のタイトルが空のとき
        XCTAssertEqual(WindowSwitcherLogic.matchIndex(windowID: 12, title: "", frame: overlappingFrame, in: candidates), 1)
    }

    func testMatchPicksSameWindowNumberEvenIfAnotherHasSameTitleAndFrame() {
        let candidates: [(windowID: UInt32?, title: String, frame: CGRect?)] = [
            (11, "新しいタブ", overlappingFrame),
            (12, "新しいタブ", overlappingFrame),
        ]
        XCTAssertEqual(WindowSwitcherLogic.matchIndex(windowID: 12, title: "新しいタブ", frame: overlappingFrame, in: candidates), 1)
    }

    func testMatchPicksSameWindowNumberAfterWindowMovedAndTitleChanged() {
        let candidates: [(windowID: UInt32?, title: String, frame: CGRect?)] = [
            (11, "下書き", overlappingFrame),
            (12, "読み込み中", nil),
        ]
        XCTAssertEqual(WindowSwitcherLogic.matchIndex(windowID: 12, title: "下書き", frame: overlappingFrame, in: candidates), 1)
    }

    func testMatchFallsBackToFrameWhenWindowNumberIsMissing() {
        // macOS 標準のタブの、後ろのタブ(12)を選んだとき。AX には前のタブ(11)だけが出る
        let candidates: [(windowID: UInt32?, title: String, frame: CGRect?)] = [
            (10, "ダウンロード", CGRect(x: 600, y: 25, width: 500, height: 400)),
            (11, "書類", overlappingFrame),
        ]
        XCTAssertEqual(WindowSwitcherLogic.matchIndex(windowID: 12, title: "写真", frame: overlappingFrame, in: candidates), 1)
    }

    func testMatchDoesNotPickDifferentWindowNumberByAppendedTitle() {
        // ほかのデスクトップの「新しいタブ」(13)を選んだとき。今のデスクトップの、番号の違うウィンドウは選ばない
        let candidates: [(windowID: UInt32?, title: String, frame: CGRect?)] = [
            (11, "新しいタブ - Google Chrome", overlappingFrame),
            (12, "カレンダー - Google Chrome", overlappingFrame),
        ]
        XCTAssertNil(WindowSwitcherLogic.matchIndex(windowID: 13, title: "新しいタブ", frame: overlappingFrame, in: candidates))
    }

    func testMatchWithoutWindowNumbersUsesTitleWithAppNameAppended() {
        let candidates: [(windowID: UInt32?, title: String, frame: CGRect?)] = [
            (nil, "受信トレイ (2) - Google Chrome", overlappingFrame),
            (nil, "受信トレイ - Google Chrome", overlappingFrame),
        ]
        XCTAssertEqual(WindowSwitcherLogic.matchIndex(windowID: 12, title: "受信トレイ", frame: overlappingFrame, in: candidates), 1)
        // どちらにも当てはまるとき、手がかりがないときは決めない
        let ambiguous: [(windowID: UInt32?, title: String, frame: CGRect?)] = [
            (nil, "メモ - Google Chrome", overlappingFrame),
            (nil, "メモ - 仕事 - Google Chrome", overlappingFrame),
        ]
        XCTAssertNil(WindowSwitcherLogic.matchIndex(windowID: 12, title: "メモ", frame: overlappingFrame, in: ambiguous))
        XCTAssertNil(WindowSwitcherLogic.matchIndex(windowID: 12, title: "", frame: overlappingFrame, in: candidates))
    }

    func testMatchIgnoresDifferentWindowNumberWhenAnotherNumberIsUnreadable() {
        // 選んだウィンドウ(12)だけ、AX の返事が間に合わなかったとき。違うとわかっている 11 は選ばない
        let candidates: [(windowID: UInt32?, title: String, frame: CGRect?)] = [
            (11, "受信トレイ - Google Chrome", overlappingFrame),
            (nil, "", nil),
        ]
        XCTAssertNil(WindowSwitcherLogic.matchIndex(windowID: 12, title: "カレンダー", frame: overlappingFrame, in: candidates))
        XCTAssertNil(WindowSwitcherLogic.matchIndex(windowID: 12, title: "", frame: overlappingFrame, in: candidates))
    }

    func testMatchPrefersSameFrameAndTitle() {
        let frame = CGRect(x: 100, y: 50, width: 800, height: 600)
        let candidates: [(windowID: UInt32?, title: String, frame: CGRect?)] = [
            (nil, "README.md", frame),
            (nil, "main.swift", frame),
        ]
        XCTAssertEqual(WindowSwitcherLogic.matchIndex(windowID: 10, title: "main.swift", frame: frame, in: candidates), 1)
    }

    func testMatchByFrameAloneWhenUnique() {
        let candidates: [(windowID: UInt32?, title: String, frame: CGRect?)] = [
            (nil, "", CGRect(x: 0, y: 25, width: 500, height: 400)),
            (nil, "", CGRect(x: 600, y: 25, width: 500, height: 400)),
        ]
        // 端数のずれは同じとみなす
        let target = CGRect(x: 600.5, y: 25, width: 499.5, height: 400)
        XCTAssertEqual(WindowSwitcherLogic.matchIndex(windowID: 10, title: "", frame: target, in: candidates), 1)
    }

    func testMatchFallsBackToUniqueTitle() {
        let candidates: [(windowID: UInt32?, title: String, frame: CGRect?)] = [
            (nil, "メモ", nil),
            (nil, "下書き", CGRect(x: 0, y: 25, width: 500, height: 400)),
        ]
        XCTAssertEqual(WindowSwitcherLogic.matchIndex(windowID: 10, title: "メモ", frame: .zero, in: candidates), 0)
    }

    func testAmbiguousMatchReturnsNil() {
        let frame = CGRect(x: 0, y: 25, width: 500, height: 400)
        let candidates: [(windowID: UInt32?, title: String, frame: CGRect?)] = [(nil, "新規タブ", frame), (nil, "新規タブ", frame)]
        // 同じ位置・大きさで同じタイトルのときは、最初のものを選ぶ
        XCTAssertEqual(WindowSwitcherLogic.matchIndex(windowID: 10, title: "新規タブ", frame: frame, in: candidates), 0)
        // 位置も大きさも違い、タイトルも 2 つあるときは決められない
        XCTAssertNil(WindowSwitcherLogic.matchIndex(windowID: 10, title: "新規タブ", frame: .zero, in: candidates))
        XCTAssertNil(WindowSwitcherLogic.matchIndex(windowID: 10, title: "", frame: .zero, in: candidates))
    }

    // MARK: - 上げ直すか

    func testRaisesAgainWhenAnotherWindowOfSameAppStaysInFront() {
        // 位置が重なっていてもずれていても同じ。ほかのアプリ(pid 2)のウィンドウは数えない
        let shifted = CGRect(x: 40, y: 60, width: 800, height: 600)
        let windows = [window(20, pid: 2), window(11), window(12, frame: shifted)]
        XCTAssertTrue(WindowSwitcherLogic.needsRaisingAgain(windowID: 12, pid: 1, frontmostPID: 1, onScreenWindows: windows))
        XCTAssertFalse(WindowSwitcherLogic.needsRaisingAgain(windowID: 11, pid: 1, frontmostPID: 1, onScreenWindows: windows))
    }

    func testDoesNotRaiseAgainAfterUserMovedToAnotherAppOrWindowIsNotVisible() {
        let windows = [window(11), window(12)]
        XCTAssertFalse(WindowSwitcherLogic.needsRaisingAgain(windowID: 12, pid: 1, frontmostPID: 2, onScreenWindows: windows))
        XCTAssertFalse(WindowSwitcherLogic.needsRaisingAgain(windowID: 12, pid: 1, frontmostPID: nil, onScreenWindows: windows))
        XCTAssertFalse(WindowSwitcherLogic.needsRaisingAgain(windowID: 13, pid: 1, frontmostPID: 1, onScreenWindows: windows))
    }

    // MARK: - 並べ方と置き場所

    func testColumnsFitWidthAndCount() {
        XCTAssertEqual(WindowSwitcherLogic.columns(count: 3, itemWidth: 200, spacing: 10, maxWidth: 2000), 3)
        // (1000 + 10) / 210 = 4.8 → 4 列
        XCTAssertEqual(WindowSwitcherLogic.columns(count: 10, itemWidth: 200, spacing: 10, maxWidth: 1000), 4)
        XCTAssertEqual(WindowSwitcherLogic.columns(count: 10, itemWidth: 200, spacing: 10, maxWidth: 100), 1)
        XCTAssertEqual(WindowSwitcherLogic.columns(count: 0, itemWidth: 200, spacing: 10, maxWidth: 1000), 1)
    }

    func testPanelIsCenteredOnEachDisplay() {
        let size = CGSize(width: 800, height: 400)
        for area in [TestDisplays.primaryVisible, TestDisplays.rightVisible, TestDisplays.aboveVisible, TestDisplays.leftFrame] {
            let frame = WindowSwitcherLogic.panelFrame(contentSize: size, in: area)
            XCTAssertEqual(frame.size, size)
            XCTAssertTrue(area.contains(frame), "\(frame) は \(area) に収まる")
            XCTAssertEqual(frame.midX, area.midX, accuracy: 1)
            XCTAssertEqual(frame.midY, area.midY, accuracy: 1)
        }
    }

    func testPanelShrinksToFitSmallDisplay() {
        let area = TestDisplays.primaryVisible // 1440×805
        let frame = WindowSwitcherLogic.panelFrame(contentSize: CGSize(width: 3000, height: 2000), in: area)
        XCTAssertEqual(frame, area)
    }
}
