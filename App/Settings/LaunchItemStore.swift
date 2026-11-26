import Combine
import Foundation

/// ショートカットで前面に出すアプリの一覧。UserDefaults に保存する。
///
/// 保存したことがなければ、最初から入っているアプリ(LaunchCommands.defaultItems)を使う。
@MainActor
final class LaunchItemStore: ObservableObject {
    private static let key = "launchItems"

    @Published private(set) var items: [LaunchItem] {
        didSet {
            if let data = LaunchItemList.encode(items) {
                defaults.set(data, forKey: Self.key)
            }
            onChange?()
        }
    }

    var onChange: (() -> Void)?

    private let defaults: UserDefaults

    init(defaultItems: [LaunchItem], defaults: UserDefaults = .standard) {
        self.defaults = defaults
        items = defaults.data(forKey: Self.key).flatMap(LaunchItemList.decode) ?? defaultItems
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
}
