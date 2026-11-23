import AppKit

/// ⌘H と同じ「アプリを隠す」で、デスクトップを表示する。もう一度実行すると戻す。
///
/// アクセシビリティの許可は要らない。隠すか戻すかの判定は Core/DesktopToggle.swift にある。
/// 隠したアプリの記録は UserDefaults に保存するので、このアプリを起動し直しても戻せる。
@MainActor
final class DesktopToggler {
    private static let stateKey = "desktop.toggleState"

    private let defaults: UserDefaults
    private var state: DesktopToggleState {
        didSet {
            if let data = DesktopToggleState.encode(state) {
                defaults.set(data, forKey: Self.stateKey)
            }
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        state = defaults.data(forKey: Self.stateKey).flatMap(DesktopToggleState.decode) ?? DesktopToggleState()
    }

    func toggle() {
        let running = targetApplications()
        var byID: [AppIdentity: NSRunningApplication] = [:]
        for app in running {
            byID[Self.identity(of: app)] = app
        }
        let states = byID.map { DesktopToggle.App(id: $0.key, isHidden: $0.value.isHidden) }

        switch DesktopToggle.plan(apps: states, hiddenByUs: state.hidden) {
        case .hide(let ids):
            let frontmost = NSWorkspace.shared.frontmostApplication.map(Self.identity(of:))
            // 前面のアプリを最後に隠す。先に隠すと、次のアプリが前面に来る動きが何度も起きる
            let ordered = ids.filter { $0 != frontmost } + ids.filter { $0 == frontmost }
            let hidden = ordered.filter { byID[$0]?.hide() == true }
            state = DesktopToggleState(hidden: hidden, frontmost: frontmost)
        case .unhide(let ids):
            for id in ids {
                byID[id]?.unhide()
            }
            if let front = state.frontmost, ids.contains(front) {
                byID[front]?.activate()
            }
            state = DesktopToggleState()
        case .none:
            break
        }
    }

    /// Dock にアイコンを持つ通常のアプリ。このアプリ自身は除く
    private func targetApplications() -> [NSRunningApplication] {
        let ownPID = ProcessInfo.processInfo.processIdentifier
        return NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && !$0.isTerminated && $0.processIdentifier != ownPID
        }
    }

    private static func identity(of app: NSRunningApplication) -> AppIdentity {
        AppIdentity(pid: app.processIdentifier, launchedAt: app.launchDate?.timeIntervalSince1970)
    }
}
