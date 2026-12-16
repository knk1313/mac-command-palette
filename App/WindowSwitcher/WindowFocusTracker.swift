import AppKit
import ApplicationServices
import CoreGraphics

/// 前面になったウィンドウを見張り、使った順(WindowRecency)を記録する。
///
/// - アプリが前面になったとき、デスクトップを移ったときに、前面のアプリのいちばん手前のウィンドウを記録する
/// - アクセシビリティの許可があれば、前面のアプリの中でウィンドウを移ったときも記録する(AXObserver)
///
/// どのウィンドウが前面になったかは、そのアプリの見えているウィンドウのうち重なり順でいちばん手前のもので決める。
/// AX のウィンドウと CGWindowList のウィンドウ番号を結びつける公開 API がないため。
@MainActor
final class WindowFocusTracker {
    private(set) var recency = WindowRecency()
    private var observers: [NSObjectProtocol] = []
    private var axObserver: AXObserver?
    private var observedPID: pid_t?
    /// 前面になった直後は重なり順が変わりきっていないことがあるので、少し待ってから読み直す
    private static let settleDelay: TimeInterval = 0.15

    func start() {
        guard observers.isEmpty else { return }
        // 起動したときの重なり順(見えているもの、見えていないものの順)で初めの順を作る
        let windows = Self.normalWindows(onScreenOnly: false)
        recency.append(unknown: windows.filter(\.isOnScreen).map(\.windowID) + windows.filter { !$0.isOnScreen }.map(\.windowID))

        let center = NSWorkspace.shared.notificationCenter
        observers.append(center.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.frontmostChanged() }
        })
        observers.append(center.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.frontmostChanged() }
        })
        frontmostChanged()
    }

    /// 一覧を開く直前に呼ぶ。今の前面のウィンドウを記録し、もうないウィンドウを記録から消す
    func refresh(existing ids: Set<UInt32>) {
        recency.prune(keeping: ids)
        recordFrontWindow()
    }

    /// ⌥⇥ で選んで前面に出したウィンドウを記録する
    func record(_ id: UInt32) {
        recency.touch(id)
    }

    // MARK: - 前面の変化

    private func frontmostChanged() {
        recordFrontWindow()
        let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.settleDelay) { [weak self] in
            MainActor.assumeIsolated {
                guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { return }
                self?.recordFrontWindow()
            }
        }
        observeFocusedWindow(of: pid)
    }

    /// 前面のアプリの、見えているウィンドウのうちいちばん手前のものを記録する
    private func recordFrontWindow() {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
              pid != ProcessInfo.processInfo.processIdentifier,
              let front = Self.normalWindows(onScreenOnly: true).first(where: { $0.pid == pid })
        else { return }
        recency.touch(front.windowID)
    }

    // MARK: - 前面のアプリの中でのウィンドウの移動

    private func observeFocusedWindow(of pid: pid_t?) {
        guard pid != observedPID else { return }
        stopObservingFocusedWindow()
        guard let pid, pid != ProcessInfo.processInfo.processIdentifier, AccessibilityPermission.isGranted else { return }

        var observer: AXObserver?
        let callback: AXObserverCallback = { _, _, _, refcon in
            guard let refcon else { return }
            let tracker = Unmanaged<WindowFocusTracker>.fromOpaque(refcon).takeUnretainedValue()
            // AXObserver の通知はメインの RunLoop で届く
            MainActor.assumeIsolated { tracker.focusedWindowChanged() }
        }
        guard AXObserverCreate(pid, callback, &observer) == .success, let observer else { return }
        let app = AXUIElementCreateApplication(pid)
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        AXObserverAddNotification(observer, app, kAXFocusedWindowChangedNotification as CFString, refcon)
        AXObserverAddNotification(observer, app, kAXMainWindowChangedNotification as CFString, refcon)
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .defaultMode)
        axObserver = observer
        observedPID = pid
    }

    private func stopObservingFocusedWindow() {
        if let axObserver {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(axObserver), .defaultMode)
        }
        axObserver = nil
        observedPID = nil
    }

    private func focusedWindowChanged() {
        recordFrontWindow()
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.settleDelay) { [weak self] in
            MainActor.assumeIsolated { self?.recordFrontWindow() }
        }
    }

    // MARK: - 読み取り

    /// 通常のウィンドウを、手前から奥の順に返す
    private static func normalWindows(onScreenOnly: Bool) -> [SwitcherWindowInfo] {
        let options: CGWindowListOption = onScreenOnly
            ? [.optionOnScreenOnly, .excludeDesktopElements]
            : [.optionAll, .excludeDesktopElements]
        let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] ?? []
        return list.compactMap(WindowCatalog.windowInfo(from:)).filter(WindowSwitcherLogic.isNormalWindow)
    }
}
