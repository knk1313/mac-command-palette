import Combine
import Foundation

/// ショートカットで前面に出すアプリの一覧。UserDefaults に保存する。
///
/// 保存したことがなければ、最初から入っているアプリ(LaunchCommands.defaultItems)を使う。
/// 保存したあとで defaultItems にアプリを書き足したときは、起動したときに一覧の最後へ足す。
@MainActor
final class LaunchItemStore: ObservableObject {
    private enum Key {
        static let items = "launchItems"
        /// これまでに一覧へ入れたことのある既定のアプリの ID。利用者が外したアプリを足し直さないために使う
        static let knownDefaultIDs = "launchKnownDefaultIDs"
    }

    @Published private(set) var items: [LaunchItem] {
        didSet {
            save()
            onChange?()
        }
    }

    var onChange: (() -> Void)?

    /// 起動したときに、新しい既定のアプリとして一覧に足したアプリの ID
    private(set) var addedDefaultIDs: [CommandID] = []

    private let defaultItems: [LaunchItem]
    private let defaults: UserDefaults

    init(defaultItems: [LaunchItem], defaults: UserDefaults = .standard) {
        self.defaultItems = defaultItems
        self.defaults = defaults
        let defaultIDs: Set<CommandID> = Set(defaultItems.map { $0.id })
        var known = defaultIDs

        if let saved = defaults.data(forKey: Key.items).flatMap(LaunchItemList.decode) {
            // 一覧に入れたことのある ID を記録する前に保存した一覧は、そのときの既定をすべて入れたことがあるものとして扱う
            if let stored = defaults.stringArray(forKey: Key.knownDefaultIDs) {
                known = Set(stored.map { CommandID(rawValue: $0) })
            }
            let merged = LaunchItemList.merging(saved: saved, defaults: defaultItems, knownDefaultIDs: known)
            items = merged.items
            addedDefaultIDs = merged.added
            known.formUnion(defaultIDs)
            if !merged.added.isEmpty { save() }
        } else {
            items = defaultItems
        }
        defaults.set(known.map { $0.rawValue }.sorted(), forKey: Key.knownDefaultIDs)
    }

    /// 一覧の最後に足す。同じアプリがすでにあれば足さずに、そちらを返す
    func add(_ item: LaunchItem) -> LaunchItem {
        if let existing = LaunchItemList.existing(item, in: items) { return existing }
        items.append(item)
        return item
    }

    func remove(_ id: CommandID) {
        items.removeAll { $0.id == id }
    }

    /// 最初から入っているアプリだけの一覧に戻す。利用者が足したアプリは外れる
    func resetToDefaults() {
        items = defaultItems
    }

    private func save() {
        if let data = LaunchItemList.encode(items) {
            defaults.set(data, forKey: Key.items)
        }
    }
}
