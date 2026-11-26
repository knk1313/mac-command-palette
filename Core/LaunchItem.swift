import Foundation

/// ショートカットで前面に出すアプリ 1 つ分の設定。
///
/// 最初から入っているアプリも、利用者が設定画面で足したアプリも、同じ形で UserDefaults に保存する。
struct LaunchItem: Codable, Hashable, Identifiable, Sendable {
    /// コマンドの ID。ショートカットの保存キーにもなるので、一度決めたら変えない
    var id: CommandID
    /// メニューや設定画面に出す名前
    var title: String
    /// アプリを探すバンドル ID。先に書いた順に探す。版によって ID が違うアプリは複数書く
    var bundleIDs: [String]
    /// バンドル ID で見つからないときに開く .app のパス
    var path: String?

    init(id: CommandID, title: String, bundleIDs: [String], path: String? = nil) {
        self.id = id
        self.title = title
        self.bundleIDs = bundleIDs
        self.path = path
    }
}

enum LaunchItemList {
    /// 利用者が足したアプリの ID の頭。最初から入っているアプリ(launch.line など)とぶつからない
    static let customPrefix = "launch.custom."

    /// アプリを呼び出すコマンドの ID か
    static func isLaunchCommand(_ id: CommandID) -> Bool {
        id.rawValue.hasPrefix("launch.")
    }

    /// 選ばれた .app から、一覧に足す項目を作る
    static func makeItem(title: String, bundleID: String?, path: String, uuid: UUID = UUID()) -> LaunchItem {
        LaunchItem(
            id: CommandID(customPrefix + uuid.uuidString),
            title: title,
            bundleIDs: bundleID.map { [$0] } ?? [],
            path: path
        )
    }

    /// 一覧にすでに入っている同じアプリ。バンドル ID かパスが同じなら同じアプリとみなす
    static func existing(_ item: LaunchItem, in items: [LaunchItem]) -> LaunchItem? {
        items.first { other in
            !Set(other.bundleIDs).isDisjoint(with: item.bundleIDs)
                || (item.path != nil && other.path == item.path)
        }
    }

    static func encode(_ items: [LaunchItem]) -> Data? {
        try? JSONEncoder().encode(items)
    }

    /// 読めなければ nil。ID が重なる項目は、先にあるほうだけを残す
    static func decode(_ data: Data) -> [LaunchItem]? {
        guard let items = try? JSONDecoder().decode([LaunchItem].self, from: data) else { return nil }
        var seen = Set<CommandID>()
        return items.filter { seen.insert($0.id).inserted }
    }

    /// 保存した一覧に、まだ一度も入れたことのない既定のアプリを最後に足す。
    ///
    /// knownDefaultIDs は、これまでに一覧へ入れたことのある既定のアプリの ID。
    /// 利用者が外した既定のアプリはここに残るので、外したまま戻さない。
    /// 戻り値の added は、今回足したアプリの ID(既定のショートカットを割り当てるのに使う)。
    static func merging(
        saved: [LaunchItem],
        defaults: [LaunchItem],
        knownDefaultIDs: Set<CommandID>
    ) -> (items: [LaunchItem], added: [CommandID]) {
        let savedIDs = Set(saved.map(\.id))
        let new = defaults.filter { !knownDefaultIDs.contains($0.id) && !savedIDs.contains($0.id) }
        return (saved + new, new.map(\.id))
    }
}
