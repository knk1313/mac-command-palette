import Foundation

/// ウィンドウを使った順(新しいものが先頭)の記録。⌥⇥ の並び順に使う。
///
/// 重なり順だけでは、ほかのデスクトップ・フルスクリーン・最小化中のウィンドウをいつ使ったかがわからない。
/// そこで、前面になったウィンドウを記録しておき、Windows の Alt+Tab と同じく最近使った順に並べる。
struct WindowRecency: Equatable, Sendable {
    /// ウィンドウ番号。先頭がいちばん最近使ったもの
    private(set) var order: [UInt32] = []

    /// 覚えておく数の上限。閉じたウィンドウは prune で消すが、念のため
    static let limit = 500

    /// いちばん最近使ったものにする
    mutating func touch(_ id: UInt32) {
        if order.first == id { return }
        order.removeAll { $0 == id }
        order.insert(id, at: 0)
        if order.count > Self.limit { order.removeLast(order.count - Self.limit) }
    }

    /// まだ記録にないウィンドウを、渡した順のまま後ろに足す(起動したときの重なり順で初めの順を作る)
    mutating func append(unknown ids: [UInt32]) {
        var known = Set(order)
        for id in ids where known.insert(id).inserted {
            order.append(id)
        }
        if order.count > Self.limit { order.removeLast(order.count - Self.limit) }
    }

    /// もうないウィンドウを記録から消す
    mutating func prune(keeping ids: Set<UInt32>) {
        order.removeAll { !ids.contains($0) }
    }

    /// 記録にあるものを使った順に並べ、記録にないものは渡した順のまま後ろに続ける
    func sorted<T>(_ items: [T], id: (T) -> UInt32) -> [T] {
        let rank = Dictionary(order.enumerated().map { ($1, $0) }) { first, _ in first }
        let known = items.enumerated()
            .compactMap { offset, item in rank[id(item)].map { (rank: $0, offset: offset, item: item) } }
            .sorted { ($0.rank, $0.offset) < ($1.rank, $1.offset) }
            .map(\.item)
        let unknown = items.filter { rank[id($0)] == nil }
        return known + unknown
    }
}
