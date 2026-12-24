import AppKit
import ApplicationServices
import CoreGraphics

/// ウィンドウの切り替えの候補 1 つ。frame は AX 座標(CGWindowList の座標と同じ)。
struct SwitcherItem: Identifiable {
    /// CGWindowList のウィンドウ番号
    let id: UInt32
    let pid: pid_t
    let title: String
    let appName: String
    let appIcon: NSImage?
    let frame: CGRect
    /// 今のデスクトップに見えているか
    let isOnScreen: Bool
    let isMinimized: Bool
    /// アプリを隠している(⌘H)か
    let isAppHidden: Bool
}

/// 切り替えの候補を集め、選んだウィンドウを前面に出す。
///
/// - 一覧は CGWindowListCopyWindowInfo で取る。許可がなくても使え、ほかのデスクトップや
///   フルスクリーンのウィンドウも入る。画面収録の許可がないとタイトルが空になるので、AX から補う
/// - 前面に出すのは AX API で行う。アクセシビリティの許可がなければ、アプリ単位で前面に出す
@MainActor
enum WindowCatalog {
    /// 応答しないアプリで一覧を開くのが遅れないようにする、AX の待ち時間(秒)
    private static let messagingTimeout: Float = 0.2
    /// 選んだウィンドウが見つからなかったときに、読み直す待ち時間(秒)。アプリが忙しく、返事が間に合わなかったときのため
    private static let retryMessagingTimeout: Float = 0.5
    /// 前面に出し終えたかを確かめるまでの時間(秒)
    private static let settleDelay: TimeInterval = 0.15
    /// 前面に出した回数。確かめるまでの間に次の切り替えがあったかを見分ける
    private static var activationCount = 0

    /// 今の候補を、最近使ったウィンドウから順に返す。tracker の記録も今の状態に合わせる
    static func currentItems(tracker: WindowFocusTracker) -> [SwitcherItem] {
        let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
        let appsByPID = Dictionary(apps.map { ($0.processIdentifier, $0) }) { first, _ in first }
        let list = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        // AX に問い合わせる数を減らすため、先に通常のウィンドウだけに絞る
        let all = list.compactMap(windowInfo(from:))
        tracker.refresh(existing: Set(all.map(\.windowID)))
        var windows = all
            .filter { appsByPID[$0.pid] != nil && WindowSwitcherLogic.isNormalWindow($0) }

        // タイトルが空のウィンドウと見えていないウィンドウは、AX でタイトルと最小化の状態を確かめる。
        // AX のウィンドウの一覧は、アプリごとに 1 回だけ読む
        var minimized = Set<UInt32>()
        if AccessibilityPermission.isGranted {
            let pids = Set(windows.filter { $0.title.isEmpty || !$0.isOnScreen }.map(\.pid))
            let axByPID = Dictionary(uniqueKeysWithValues: pids.map { ($0, axWindows(of: $0, timeout: messagingTimeout)) })
            for index in windows.indices {
                guard let axList = axByPID[windows[index].pid], !axList.isEmpty else { continue }
                guard let match = WindowSwitcherLogic.matchIndex(
                    windowID: windows[index].windowID, title: windows[index].title, frame: windows[index].frame,
                    in: axList.map(\.key)
                ) else { continue }
                if windows[index].title.isEmpty { windows[index].title = axList[match].key.title }
                if axList[match].isMinimized { minimized.insert(windows[index].windowID) }
            }
        }

        let ownPID = ProcessInfo.processInfo.processIdentifier
        let frontmostPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        return WindowSwitcherLogic.candidates(
            from: windows, regularApps: Set(appsByPID.keys), excluding: ownPID, frontmostPID: frontmostPID,
            recency: tracker.recency
        )
            .map { info in
                let app = appsByPID[info.pid]
                return SwitcherItem(
                    id: info.windowID,
                    pid: info.pid,
                    title: info.title,
                    appName: app?.localizedName ?? "",
                    appIcon: app?.icon,
                    frame: info.frame,
                    isOnScreen: info.isOnScreen,
                    isMinimized: minimized.contains(info.windowID),
                    isAppHidden: app?.isHidden ?? false
                )
            }
    }

    /// 選んだウィンドウを前面に出す。
    ///
    /// アクセシビリティの許可があれば、そのウィンドウを最小化から戻して手前に上げ、アプリを前面にする。
    /// 許可がないとき、または AX のウィンドウと照らし合わせられないときは、アプリのウィンドウをまとめて前面に出す。
    /// (オプションなしの activate() は、このアプリから呼ぶとアプリだけが前面になり、ウィンドウの重なりが変わらないことがあった)
    static func activate(_ item: SwitcherItem) {
        guard let app = NSRunningApplication(processIdentifier: item.pid), !app.isTerminated else {
            NSSound.beep()
            return
        }
        activationCount += 1
        if app.isHidden { app.unhide() }
        guard AccessibilityPermission.isGranted else {
            app.activate(options: [.activateAllWindows])
            return
        }

        guard let entry = axEntry(for: item, timeout: messagingTimeout)
            ?? axEntry(for: item, timeout: retryMessagingTimeout)
        else {
            app.activate(options: [.activateAllWindows])
            return
        }

        if entry.isMinimized {
            entry.element.setValue(kCFBooleanFalse, of: kAXMinimizedAttribute)
        }
        // アプリが前面になる時点で選んだウィンドウが手前にあるように、先にメインにして上げる。
        // 前面になるときに、アプリが前に使っていたウィンドウを上げ直すことがあるので、そのあとにもう一度上げる
        makeMainAndRaise(entry.element)
        let application = AXUIElementCreateApplication(item.pid)
        AXUIElementSetMessagingTimeout(application, messagingTimeout)
        application.setValue(kCFBooleanTrue, of: kAXFrontmostAttribute)
        makeMainAndRaise(entry.element)
        raiseAgainIfNeeded(windowID: item.id, pid: item.pid)
    }

    private static func axEntry(for item: SwitcherItem, timeout: Float) -> AXEntry? {
        let axList = axWindows(of: item.pid, timeout: timeout)
        return WindowSwitcherLogic.matchIndex(
            windowID: item.id, title: item.title, frame: item.frame, in: axList.map(\.key)
        ).map { axList[$0] }
    }

    private static func makeMainAndRaise(_ window: AXUIElement) {
        window.setValue(kCFBooleanTrue, of: kAXMainAttribute)
        AXUIElementPerformAction(window, kAXRaiseAction as CFString)
    }

    /// 前面への切り替えは非同期で、AX の戻り値では終わったかがわからない。
    /// 少し待って重なり順を読み、同じアプリの別のウィンドウが手前に残っていたら、1 回だけ上げ直す
    /// (ウィンドウ番号を読めないときは上げ直さない)
    private static func raiseAgainIfNeeded(windowID: UInt32, pid: pid_t) {
        let count = activationCount
        DispatchQueue.main.asyncAfter(deadline: .now() + settleDelay) {
            MainActor.assumeIsolated {
                guard count == activationCount,
                      WindowSwitcherLogic.needsRaisingAgain(
                          windowID: windowID,
                          pid: pid,
                          frontmostPID: NSWorkspace.shared.frontmostApplication?.processIdentifier,
                          onScreenWindows: WindowFocusTracker.normalWindows(onScreenOnly: true)
                      ),
                      let entry = axWindows(of: pid, timeout: retryMessagingTimeout).first(where: { $0.key.windowID == windowID })
                else { return }
                makeMainAndRaise(entry.element)
            }
        }
    }

    // MARK: - 読み取り

    static func windowInfo(from entry: [String: Any]) -> SwitcherWindowInfo? {
        guard let number = entry[kCGWindowNumber as String] as? UInt32,
              let pid = entry[kCGWindowOwnerPID as String] as? pid_t,
              let boundsValue = entry[kCGWindowBounds as String] as? NSDictionary,
              let bounds = CGRect(dictionaryRepresentation: boundsValue as CFDictionary)
        else { return nil }
        return SwitcherWindowInfo(
            windowID: number,
            pid: pid,
            title: entry[kCGWindowName as String] as? String ?? "",
            frame: bounds,
            layer: entry[kCGWindowLayer as String] as? Int ?? -1,
            alpha: entry[kCGWindowAlpha as String] as? Double ?? 0,
            isOnScreen: entry[kCGWindowIsOnscreen as String] as? Bool ?? false
        )
    }

    /// AX のウィンドウ 1 枚と、照らし合わせに使う値。値は読んだときのもので、読み直さない
    private struct AXEntry {
        let element: AXUIElement
        let key: (windowID: UInt32?, title: String, frame: CGRect?)
        let isMinimized: Bool
    }

    /// アプリの AX のウィンドウ。標準のウィンドウ(AXStandardWindow)だけにする。
    ///
    /// ウィンドウの要素はアプリの要素とは別の参照で、待ち時間の設定を引き継がないので、1 枚ずつ設定する
    private static func axWindows(of pid: pid_t, timeout: Float) -> [AXEntry] {
        let application = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(application, timeout)
        guard let value = application.value(of: kAXWindowsAttribute),
              CFGetTypeID(value) == CFArrayGetTypeID(),
              let elements = value as? [AXUIElement]
        else { return [] }
        return elements.compactMap { element in
            AXUIElementSetMessagingTimeout(element, timeout)
            let subrole = element.value(of: kAXSubroleAttribute) as? String
            guard subrole == nil || subrole == kAXStandardWindowSubrole as String else { return nil }
            let window = AXWindow(element: element, application: application)
            return AXEntry(
                element: element,
                key: (
                    windowID: AXWindowNumber.read(from: element),
                    title: element.value(of: kAXTitleAttribute) as? String ?? "",
                    frame: window.frame
                ),
                isMinimized: window.isMinimized
            )
        }
    }
}
