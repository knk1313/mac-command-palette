import AppKit
import Carbon.HIToolbox
import SwiftUI

/// ウィンドウの切り替え(⌥⇥)のパネルを開き、選んだウィンドウを前面に出す。
///
/// - ショートカットを押すたびに選ぶ候補を進める(逆順のコマンドなら戻す)
/// - ショートカットの修飾キー(⇧ を除く。既定は ⌥)を離したら、選んでいるウィンドウに切り替える。
///   修飾キーの状態は、パネルを開いている間だけ NSEvent.modifierFlags を見て調べる。許可は要らない
/// - esc で閉じる。矢印キーで選び、↩ でも切り替える。項目を押しても切り替える
///
/// 一覧はマウスのある画面の中央に出す。前面のアプリを切り替えない(nonactivating)パネルなので、
/// 閉じただけなら元のウィンドウにキーの入力が戻る。
@MainActor
final class WindowSwitcherController {
    private let model = WindowSwitcherModel()
    private let thumbnails = WindowThumbnailLoader()
    private let tracker = WindowFocusTracker()
    private var panel: NSPanel?
    private var keyMonitor: Any?
    private var modifierTimer: Timer?
    private var resignObserver: NSObjectProtocol?
    /// 離したら切り替える修飾キー
    private var heldModifiers: NSEvent.ModifierFlags = []

    var isVisible: Bool { panel?.isVisible ?? false }

    /// 使った順の記録を始める。並び順を正しくするため、起動したときに呼ぶ
    func startTracking() {
        tracker.start()
    }

    /// ショートカットかメニューから呼ぶ。
    ///
    /// holding は、離したら切り替える修飾キー。メニューから呼んだときは何も押されていないので、
    /// 開いてすぐに、1 つ前に使ったウィンドウへ切り替わる。
    func step(backward: Bool, holding: NSEvent.ModifierFlags, nextKey: String?, previousKey: String?) {
        if isVisible {
            model.selectedIndex = WindowSwitcherLogic.step(from: model.selectedIndex, count: model.items.count, backward: backward)
            return
        }
        open(backward: backward, holding: holding, nextKey: nextKey, previousKey: previousKey)
    }

    // MARK: - 開く・閉じる

    private func open(backward: Bool, holding: NSEvent.ModifierFlags, nextKey: String?, previousKey: String?) {
        let items = WindowCatalog.currentItems(tracker: tracker)
        guard !items.isEmpty else {
            NSSound.beep()
            return
        }
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main else { return }
        // 画面の端に少し余白を残す
        let area = screen.visibleFrame.insetBy(dx: screen.visibleFrame.width * 0.04, dy: screen.visibleFrame.height * 0.04)

        model.items = items
        // メニューから呼んだとき(修飾キーなし)はすぐに切り替わるので、逆順でも 1 つ前のウィンドウを選ぶ
        let startsFromEnd = backward && !holding.intersection([.control, .option, .command]).isEmpty
        model.selectedIndex = startsFromEnd ? items.count - 1 : WindowSwitcherLogic.initialSelection(count: items.count)
        model.thumbnails = [:]
        model.canCapture = WindowThumbnailLoader.canCapture
        model.canRaiseWindows = AccessibilityPermission.isGranted
        model.nextKey = nextKey
        model.previousKey = previousKey
        model.columns = WindowSwitcherLogic.columns(
            count: items.count,
            itemWidth: WindowSwitcherView.itemWidth,
            spacing: WindowSwitcherView.spacing,
            maxWidth: area.width - WindowSwitcherView.padding * 2
        )
        let notices = (model.canCapture ? 0 : 1) + (model.canRaiseWindows ? 0 : 1)
        let size = WindowSwitcherView.contentSize(count: items.count, columns: model.columns, notices: notices)

        let panel = self.panel ?? makePanel()
        self.panel = panel
        panel.setFrame(WindowSwitcherLogic.panelFrame(contentSize: size, in: area), display: true)
        panel.makeKeyAndOrderFront(nil)

        heldModifiers = holding.intersection([.control, .option, .command])
        startKeyMonitor()
        startModifierWatch()
        thumbnails.load(
            ids: items.map(\.id),
            maxSize: CGSize(width: WindowSwitcherView.itemWidth - 12, height: WindowSwitcherView.thumbnailHeight)
        ) { [weak self] id, image in
            guard let self, self.isVisible else { return }
            self.model.thumbnails[id] = image
        }
    }

    private func close() {
        stopModifierWatch()
        stopKeyMonitor()
        thumbnails.cancel()
        panel?.orderOut(nil)
    }

    /// 選んでいるウィンドウに切り替える
    private func commit() {
        let index = model.selectedIndex
        let item = model.items.indices.contains(index) ? model.items[index] : nil
        close()
        if let item {
            tracker.record(item.id)
            WindowCatalog.activate(item)
        }
    }

    // MARK: - 修飾キーを離したことの検知

    private func startModifierWatch() {
        stopModifierWatch()
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkModifiers() }
        }
        // メニューの操作中なども止まらないように、common のモードで回す
        RunLoop.main.add(timer, forMode: .common)
        modifierTimer = timer
    }

    private func stopModifierWatch() {
        modifierTimer?.invalidate()
        modifierTimer = nil
    }

    private func checkModifiers() {
        guard isVisible else { return stopModifierWatch() }
        let pressed = NSEvent.modifierFlags.intersection([.control, .option, .command])
        if !pressed.isSuperset(of: heldModifiers) || heldModifiers.isEmpty {
            commit()
        }
    }

    // MARK: - キーの操作

    private func startKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            return self.handle(event)
        }
    }

    private func stopKeyMonitor() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        keyMonitor = nil
    }

    /// 扱ったキーは nil を返して捨てる
    private func handle(_ event: NSEvent) -> NSEvent? {
        guard let panel, event.window === panel else { return event }
        let count = model.items.count
        switch Int(event.keyCode) {
        case kVK_Escape:
            close()
        case kVK_Return, kVK_ANSI_KeypadEnter:
            commit()
        case kVK_RightArrow:
            model.selectedIndex = WindowSwitcherLogic.step(from: model.selectedIndex, count: count, backward: false)
        case kVK_LeftArrow:
            model.selectedIndex = WindowSwitcherLogic.step(from: model.selectedIndex, count: count, backward: true)
        case kVK_DownArrow:
            model.selectedIndex = WindowSwitcherLogic.move(from: model.selectedIndex, count: count, columns: model.columns, rows: 1)
        case kVK_UpArrow:
            model.selectedIndex = WindowSwitcherLogic.move(from: model.selectedIndex, count: count, columns: model.columns, rows: -1)
        default:
            break
        }
        // パネルには入力欄がないので、ほかのキーも捨てて警告音を鳴らさない
        return nil
    }

    // MARK: - パネル

    private func makePanel() -> NSPanel {
        let panel = SwitcherPanel(
            contentRect: .zero,
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        let view = WindowSwitcherView(model: model) { [weak self] index in
            guard let self else { return }
            self.model.selectedIndex = index
            self.commit()
        }
        panel.contentView = NSHostingView(rootView: view)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        // フルスクリーンのアプリの上でも、メニューより手前に出す
        panel.level = .popUpMenu
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]

        // ほかのアプリやウィンドウを押したら閉じる
        resignObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification,
            object: panel,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
        return panel
    }
}

/// 前面のアプリを切り替えずに、キーの入力を受けられる枠のないパネル
private final class SwitcherPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}
