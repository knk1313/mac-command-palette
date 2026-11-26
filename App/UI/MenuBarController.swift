import AppKit

/// メニューバーのアイコンとメニュー。
///
/// 項目は CommandRegistry に登録されたコマンドから作る。メニュー独自の項目は、権限の案内だけ。
@MainActor
final class MenuBarController: NSObject, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let menu = NSMenu()
    private let permissionItem = NSMenuItem()
    private let permissionSeparator = NSMenuItem.separator()
    private var commandItems: [CommandID: NSMenuItem] = [:]
    private var keyBindings: [CommandID: KeyCombo] = [:]

    private let commands: CommandRegistry
    private let onShowPermission: () -> Void

    init(commands: CommandRegistry, onShowPermission: @escaping () -> Void) {
        self.commands = commands
        self.onShowPermission = onShowPermission
        super.init()

        if let button = statusItem.button {
            let image = NSImage(systemSymbolName: "rectangle.split.2x1", accessibilityDescription: "Mac Command Palette")
            image?.isTemplate = true
            button.image = image
        }

        buildMenu()
        menu.delegate = self
        statusItem.menu = menu
    }

    /// メニューに表示するショートカットを更新する
    func update(keyBindings: [CommandID: KeyCombo]) {
        self.keyBindings = keyBindings
        for (id, item) in commandItems {
            let combo = commands.command(for: id)?.menuDisplayShortcut(keyBindings: keyBindings)
            item.keyEquivalent = combo?.menuKeyEquivalent ?? ""
            item.keyEquivalentModifierMask = combo?.menuModifierMask ?? []
        }
    }

    /// コマンドの登録が変わったときに、コマンドの項目を作り直す
    func rebuild() {
        for item in commandItems.values {
            menu.removeItem(item)
        }
        while let last = menu.items.last, last !== permissionSeparator, last.isSeparatorItem {
            menu.removeItem(last)
        }
        commandItems = [:]
        addCommandItems()
        update(keyBindings: keyBindings)
    }

    private func buildMenu() {
        permissionItem.title = "アクセシビリティの許可が必要です…"
        permissionItem.image = NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: nil)
        permissionItem.target = self
        permissionItem.action = #selector(showPermission)
        menu.addItem(permissionItem)
        menu.addItem(permissionSeparator)
        addCommandItems()
    }

    /// 登録のまとまりごとに項目を足し、まとまりの間に区切り線を入れる。空のまとまりは飛ばす
    private func addCommandItems() {
        for (index, section) in commands.sections.filter({ !$0.isEmpty }).enumerated() {
            if index > 0 { menu.addItem(.separator()) }
            for command in section {
                let item = NSMenuItem(title: command.title, action: #selector(runCommand(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = command.id.rawValue
                commandItems[command.id] = item
                menu.addItem(item)
            }
        }
    }

    // MARK: - NSMenuDelegate

    /// 開くたびに、権限の状態と、切り替えるコマンドのチェックを反映する
    func menuNeedsUpdate(_ menu: NSMenu) {
        let granted = AccessibilityPermission.isGranted
        permissionItem.isHidden = granted
        permissionSeparator.isHidden = granted

        for (id, item) in commandItems {
            guard let isChecked = commands.command(for: id)?.isChecked else { continue }
            item.state = isChecked() ? .on : .off
        }
    }

    // MARK: - Actions

    @objc private func runCommand(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String else { return }
        commands.run(CommandID(raw))
    }

    @objc private func showPermission() {
        onShowPermission()
    }
}
