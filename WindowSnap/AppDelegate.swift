import AppKit

/// 起動時に各部品を組み立てる。
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private lazy var settings = AppSettings()
    private lazy var windowManager = WindowManager(settings: settings)
    private lazy var hotKeys = HotKeyCenter()
    private lazy var permissionWindow = PermissionWindowController()
    private lazy var settingsWindow = SettingsWindowController(settings: settings) { [weak self] isRecording in
        self?.setHotKeysPaused(isRecording)
    }
    private var menuBar: MenuBarController?
    /// 設定画面でショートカットを入力している間は、グローバルホットキーを止める
    private var hotKeysPaused = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        windowManager.onPermissionMissing = { [weak self] in
            self?.permissionWindow.show()
        }

        menuBar = MenuBarController(
            onAction: { [weak self] action in self?.windowManager.perform(action) },
            onShowPermission: { [weak self] in self?.permissionWindow.show() },
            onShowSettings: { [weak self] in self?.settingsWindow.show() }
        )

        settings.onKeyBindingsChange = { [weak self] in
            self?.applyKeyBindings()
        }
        applyKeyBindings()

        if !AccessibilityPermission.check(prompt: false) {
            permissionWindow.show()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotKeys.unregisterAll()
    }

    private func setHotKeysPaused(_ paused: Bool) {
        hotKeysPaused = paused
        applyKeyBindings()
    }

    /// 設定のショートカットを登録し直し、メニューの表示も合わせる
    private func applyKeyBindings() {
        let bindings = settings.keyBindings
        hotKeys.unregisterAll()
        menuBar?.update(keyBindings: bindings)
        guard !hotKeysPaused else { return }

        var unavailable = Set<SnapAction>()
        for action in SnapAction.allCases {
            guard let combo = bindings[action] else { continue }
            let registered = hotKeys.register(combo) { [weak self] in
                self?.windowManager.perform(action)
            }
            if !registered { unavailable.insert(action) }
        }
        settings.unavailableActions = unavailable
    }
}
