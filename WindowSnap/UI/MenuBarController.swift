import AppKit

/// メニューバーのアイコンとメニュー。
@MainActor
final class MenuBarController: NSObject, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let menu = NSMenu()
    private let permissionItem = NSMenuItem()
    private let permissionSeparator = NSMenuItem.separator()
    private let loginItem = NSMenuItem()
    private var actionItems: [SnapAction: NSMenuItem] = [:]

    private let onAction: (SnapAction) -> Void
    private let onShowPermission: () -> Void
    private let onShowSettings: () -> Void

    init(
        onAction: @escaping (SnapAction) -> Void,
        onShowPermission: @escaping () -> Void,
        onShowSettings: @escaping () -> Void
    ) {
        self.onAction = onAction
        self.onShowPermission = onShowPermission
        self.onShowSettings = onShowSettings
        super.init()

        if let button = statusItem.button {
            let image = NSImage(systemSymbolName: "rectangle.split.2x1", accessibilityDescription: "WindowSnap")
            image?.isTemplate = true
            button.image = image
        }

        buildMenu()
        menu.delegate = self
        statusItem.menu = menu
    }

    /// メニューに表示するショートカットを更新する
    func update(keyBindings: [SnapAction: KeyCombo]) {
        for (action, item) in actionItems {
            let combo = keyBindings[action]
            item.keyEquivalent = combo?.menuKeyEquivalent ?? ""
            item.keyEquivalentModifierMask = combo?.menuModifierMask ?? []
        }
    }

    private func buildMenu() {
        permissionItem.title = "アクセシビリティの許可が必要です…"
        permissionItem.image = NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: nil)
        permissionItem.target = self
        permissionItem.action = #selector(showPermission)
        menu.addItem(permissionItem)
        menu.addItem(permissionSeparator)

        for group in SnapAction.groups {
            for action in group {
                let item = NSMenuItem(title: action.title, action: #selector(performAction(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = action.rawValue
                actionItems[action] = item
                menu.addItem(item)
            }
            menu.addItem(.separator())
        }

        let settings = NSMenuItem(title: "設定…", action: #selector(showSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)

        loginItem.title = "ログイン時に起動"
        loginItem.target = self
        loginItem.action = #selector(toggleLaunchAtLogin)
        menu.addItem(loginItem)

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "WindowSnap を終了", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    // MARK: - NSMenuDelegate

    /// 開くたびに、権限とログイン項目の状態を反映する
    func menuNeedsUpdate(_ menu: NSMenu) {
        let granted = AccessibilityPermission.isGranted
        permissionItem.isHidden = granted
        permissionSeparator.isHidden = granted
        loginItem.state = LoginItem.isEnabled ? .on : .off
    }

    // MARK: - Actions

    @objc private func performAction(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let action = SnapAction(rawValue: raw) else { return }
        onAction(action)
    }

    @objc private func showPermission() {
        onShowPermission()
    }

    @objc private func showSettings() {
        onShowSettings()
    }

    @objc private func toggleLaunchAtLogin() {
        do {
            try LoginItem.setEnabled(!LoginItem.isEnabled)
        } catch {
            NSApp.activate()
            let alert = NSAlert(error: error)
            alert.messageText = "ログイン時の起動を切り替えられませんでした"
            alert.runModal()
        }
    }
}
