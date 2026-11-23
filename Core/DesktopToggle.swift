import Foundation

/// アプリを見分けるための値。
///
/// PID は再起動のあとにほかのアプリで使い回されることがあるため、起動した時刻と組にする。
struct AppIdentity: Codable, Hashable, Sendable {
    let pid: Int32
    /// 起動した時刻(1970 年からの秒)。取れないアプリでは nil
    let launchedAt: Double?
}

/// 「デスクトップを表示」で隠したアプリの記録。
///
/// UserDefaults に保存し、このアプリを起動し直しても戻せるようにする。
struct DesktopToggleState: Codable, Equatable, Sendable {
    /// 前回隠したアプリ
    var hidden: [AppIdentity] = []
    /// 隠す直前に前面にあったアプリ。戻すときに前面へ戻す
    var frontmost: AppIdentity?

    static func encode(_ state: DesktopToggleState) -> Data? {
        try? JSONEncoder().encode(state)
    }

    /// 壊れたデータなら nil
    static func decode(_ data: Data) -> DesktopToggleState? {
        try? JSONDecoder().decode(DesktopToggleState.self, from: data)
    }
}

/// 「デスクトップを表示」で、アプリを隠すか戻すかの判定。
///
/// 1 回目は見えているアプリをすべて隠し、隠したアプリを覚えておく。
/// もう一度押したとき、覚えたアプリがまだ 1 つでも隠れていれば、それらを戻す。
/// ⌘Tab などで自分で全部戻したあとなら、また隠す。
enum DesktopToggle {
    /// 判定に使うアプリの状態
    struct App: Equatable {
        let id: AppIdentity
        let isHidden: Bool
    }

    enum Plan: Equatable {
        /// 見えているアプリを隠す
        case hide([AppIdentity])
        /// このコマンドで隠し、まだ隠れたままのアプリを戻す
        case unhide([AppIdentity])
        /// 隠すアプリも戻すアプリもない
        case none
    }

    /// - Parameters:
    ///   - apps: 今動いている、ウィンドウを持つアプリ(このアプリ自身は除く)
    ///   - hiddenByUs: 前回このコマンドで隠したアプリ
    static func plan(apps: [App], hiddenByUs: [AppIdentity]) -> Plan {
        let stillHidden = Set(apps.filter(\.isHidden).map(\.id))
        let toRestore = hiddenByUs.filter { stillHidden.contains($0) }
        if !toRestore.isEmpty { return .unhide(toRestore) }

        let visible = apps.filter { !$0.isHidden }.map(\.id)
        return visible.isEmpty ? .none : .hide(visible)
    }
}
