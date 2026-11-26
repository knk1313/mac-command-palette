import XCTest

final class LaunchItemTests: XCTestCase {
    private let chrome = LaunchItem(id: "launch.chrome", title: "Google Chrome", bundleIDs: ["com.google.Chrome"])
    private let teams = LaunchItem(
        id: "launch.teams",
        title: "Microsoft Teams",
        bundleIDs: ["com.microsoft.teams2", "com.microsoft.teams"]
    )

    func testRoundTrip() throws {
        let custom = LaunchItemList.makeItem(title: "Muse", bundleID: "com.meta.endo", path: "/Applications/Muse.app")
        let items = [chrome, teams, custom]
        let data = try XCTUnwrap(LaunchItemList.encode(items))
        XCTAssertEqual(LaunchItemList.decode(data), items)
    }

    func testEmptyListRoundTrip() throws {
        let data = try XCTUnwrap(LaunchItemList.encode([]))
        XCTAssertEqual(LaunchItemList.decode(data), [])
    }

    func testBrokenDataIsNil() {
        XCTAssertNil(LaunchItemList.decode(Data("not json".utf8)))
    }

    func testDuplicateIDKeepsFirst() throws {
        let renamed = LaunchItem(id: "launch.chrome", title: "別の名前", bundleIDs: ["x"])
        let data = try XCTUnwrap(LaunchItemList.encode([chrome, renamed]))
        XCTAssertEqual(LaunchItemList.decode(data), [chrome])
    }

    func testCustomItemGetsUniqueLaunchID() {
        let item = LaunchItemList.makeItem(title: "Muse", bundleID: "com.meta.endo", path: "/Applications/Muse.app")
        let other = LaunchItemList.makeItem(title: "Muse", bundleID: "com.meta.endo", path: "/Applications/Muse.app")
        XCTAssertNotEqual(item.id, other.id)
        XCTAssertTrue(item.id.rawValue.hasPrefix(LaunchItemList.customPrefix))
        XCTAssertTrue(LaunchItemList.isLaunchCommand(item.id))
        XCTAssertFalse(LaunchItemList.isLaunchCommand("window.leftHalf"))
    }

    func testAppWithoutBundleIDKeepsOnlyPath() {
        let item = LaunchItemList.makeItem(title: "Tool", bundleID: nil, path: "/Applications/Tool.app")
        XCTAssertEqual(item.bundleIDs, [])
        XCTAssertEqual(item.path, "/Applications/Tool.app")
    }

    func testExistingFindsSameBundleID() {
        // Teams の古い ID で足そうとしても、一覧の Teams と同じアプリとみなす
        let picked = LaunchItemList.makeItem(title: "Teams", bundleID: "com.microsoft.teams", path: "/Applications/Teams.app")
        XCTAssertEqual(LaunchItemList.existing(picked, in: [chrome, teams]), teams)
    }

    func testExistingFindsSamePath() {
        let tool = LaunchItemList.makeItem(title: "Tool", bundleID: nil, path: "/Applications/Tool.app")
        let again = LaunchItemList.makeItem(title: "Tool", bundleID: nil, path: "/Applications/Tool.app")
        XCTAssertEqual(LaunchItemList.existing(again, in: [chrome, tool]), tool)
    }

    func testMergingAppendsNewDefault() {
        // 保存したあとで、コードの既定に Teams を書き足した
        let custom = LaunchItemList.makeItem(title: "Tool", bundleID: nil, path: "/Applications/Tool.app")
        let result = LaunchItemList.merging(saved: [chrome, custom], defaults: [chrome, teams], knownDefaultIDs: [chrome.id])
        XCTAssertEqual(result.items, [chrome, custom, teams], "新しい既定のアプリは最後に足す")
        XCTAssertEqual(result.added, [teams.id])
    }

    func testMergingKeepsRemovedDefaultRemoved() {
        // 利用者が Teams を外した。一覧に入れたことのある既定なので足し直さない
        let result = LaunchItemList.merging(saved: [chrome], defaults: [chrome, teams], knownDefaultIDs: [chrome.id, teams.id])
        XCTAssertEqual(result.items, [chrome])
        XCTAssertEqual(result.added, [])
    }

    func testMergingDoesNotDuplicateSavedDefault() {
        // 一覧に入れたことの記録がなくても、すでに一覧にあるアプリは重ねない
        let result = LaunchItemList.merging(saved: [teams, chrome], defaults: [chrome, teams], knownDefaultIDs: [])
        XCTAssertEqual(result.items, [teams, chrome], "利用者の並び順を保つ")
        XCTAssertEqual(result.added, [])
    }

    func testNewAppIsNotExisting() {
        let picked = LaunchItemList.makeItem(title: "Muse", bundleID: "com.meta.endo", path: "/Applications/Muse.app")
        XCTAssertNil(LaunchItemList.existing(picked, in: [chrome, teams]))
    }
}
