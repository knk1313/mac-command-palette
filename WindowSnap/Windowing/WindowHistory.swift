import ApplicationServices

/// ウィンドウを見分けるためのキー。同じウィンドウの AXUIElement は CFEqual で等しくなる。
struct WindowKey: Hashable {
    let element: AXUIElement

    static func == (lhs: WindowKey, rhs: WindowKey) -> Bool {
        CFEqual(lhs.element, rhs.element)
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(CFHash(element))
    }
}

/// ウィンドウごとの WindowRecord を保存する。
///
/// 閉じたウィンドウの記録がたまり続けないよう、古いものから捨てる。
@MainActor
final class WindowHistory {
    private let capacity: Int
    private var records: [WindowKey: WindowRecord] = [:]
    /// 古い順
    private var order: [WindowKey] = []

    init(capacity: Int = 64) {
        self.capacity = capacity
    }

    func record(for key: WindowKey) -> WindowRecord? {
        records[key]
    }

    func save(_ record: WindowRecord, for key: WindowKey) {
        order.removeAll { $0 == key }
        order.append(key)
        records[key] = record
        while order.count > capacity {
            records[order.removeFirst()] = nil
        }
    }

    func remove(_ key: WindowKey) {
        order.removeAll { $0 == key }
        records[key] = nil
    }
}
