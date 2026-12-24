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
            let axByPID = Dictionary(uniqueKeysWithValues: pids.map { ($0, axWindows(of: $0)) })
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
        if app.isHidden { app.unhide() }
        guard AccessibilityPermission.isGranted else {
            app.activate(options: [.activateAllWindows])
            return
        }

        let appElement = AXUIElementCreateApplication(item.pid)
        AXUIElementSetMessagingTimeout(appElement, messagingTimeout)
        let axList = axWindows(of: item.pid, appElement: appElement)
        guard let match = WindowSwitcherLogic.matchIndex(
            windowID: item.id, title: item.title, frame: item.frame, in: axList.map(\.key)
        ) else {
            app.activate(options: [.activateAllWindows])
            return
        }

        let window = axList[match].element
        if axList[match].isMinimized {
            window.setValue(kCFBooleanFalse, of: kAXMinimizedAttribute)
        }
        // アプリを前面にしてから、選んだウィンドウを手前に上げ、メインのウィンドウにする
        appElement.setValue(kCFBooleanTrue, of: kAXFrontmostAttribute)
        AXUIElementPerformAction(window, kAXRaiseAction as CFString)
        window.setValue(kCFBooleanTrue, of: kAXMainAttribute)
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
    private static func axWindows(of pid: pid_t, appElement: AXUIElement? = nil) -> [AXEntry] {
        let application = appElement ?? AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(application, messagingTimeout)
        guard let value = application.value(of: kAXWindowsAttribute),
              CFGetTypeID(value) == CFArrayGetTypeID(),
              let elements = value as? [AXUIElement]
        else { return [] }
        return elements.compactMap { element in
            AXUIElementSetMessagingTimeout(element, messagingTimeout)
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
