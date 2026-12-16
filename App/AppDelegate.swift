import AppKit

/// 起動時に各部品を組み立てる。
///
/// 操作はすべて CommandRegistry に登録し、ホットキーとメニューバーはその登録内容から作る。
/// 呼び出し口(ランチャーなど)を足すときも、`commands.run(_:)` を呼ぶだけにする。
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private lazy var launchItems = LaunchItemStore(defaultItems: LaunchCommands.defaultItems)
    private lazy var commands: CommandRegistry = makeCommands()
    // アプリの呼び出しは、いまの一覧ではなく最初から入っているアプリすべての既定を使う。
    // 一覧から外したアプリも、「既定に戻す」で一覧と一緒にショートカットが戻る
    private lazy var settings = AppSettings(
        defaultKeyBindings: commands.defaultKeyBindings.merging(LaunchCommands.defaultKeyBindings) { current, _ in current }
    )
    private lazy var windowManager = WindowManager(settings: settings)
    private lazy var hotKeys = HotKeyCenter()
    private lazy var permissionWindow = PermissionWindowController()
    private lazy var settingsWindow = SettingsWindowController(
        settings: settings,
        launchItems: launchItems,
        clipboardHistory: clipboardHistory,
        commands: commands
    ) { [weak self] isRecording in
        self?.setHotKeysPaused(isRecording)
    }
    private lazy var clipboardHistory = ClipboardHistoryStore(retention: settings.clipboardRetention)
    private lazy var clipboardMonitor = ClipboardMonitor()
    private lazy var clipboardPanel = ClipboardHistoryPanelController(store: clipboardHistory, monitor: clipboardMonitor)
    private lazy var windowSwitcher = WindowSwitcherController()
    private var menuBar: MenuBarController?
    /// アプリの呼び出しのまとまりが、登録の何番目にあるか。一覧を変えたら、ここを差し替える
    private var launchSectionIndex = 0
    /// 設定画面でショートカットを入力している間は、グローバルホットキーを止める
    private var hotKeysPaused = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        windowManager.onPermissionMissing = { [weak self] in
            self?.permissionWindow.show()
        }

        menuBar = MenuBarController(commands: commands) { [weak self] in
            self?.permissionWindow.show()
        }

        settings.onKeyBindingsChange = { [weak self] in
            self?.applyKeyBindings()
        }
        launchItems.onChange = { [weak self] in
            self?.reloadLaunchCommands()
        }
        clipboardMonitor.onCopy = { [weak self] text, source in
            self?.clipboardHistory.record(text, source: source)
        }
        settings.onClipboardHistoryChange = { [weak self] in
            self?.applyClipboardSettings()
        }
        applyClipboardSettings()
        windowSwitcher.startTracking()
        assignShortcutsToAddedDefaults()
        applyKeyBindings()

        if !AccessibilityPermission.check(prompt: false) {
            permissionWindow.show()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotKeys.unregisterAll()
        clipboardMonitor.stop()
        clipboardHistory.saveNow()
    }

    /// すべてのコマンドを登録する。新しいコマンドはここにまとまりとして足す。
    private func makeCommands() -> CommandRegistry {
        let registry = CommandRegistry()
        let windowSections = WindowCommands.sections { [weak self] action in
            self?.windowManager.perform(action)
        }
        for section in windowSections {
            registry.addSection(section)
        }
        registry.addSection(SwitcherCommands.section { [weak self] id, backward in
            self?.stepWindowSwitcher(id: id, backward: backward)
        })
        launchSectionIndex = registry.sections.count
        // 利用者が一覧を空にしても、あとで足せるように場所を取っておく
        registry.addSection(LaunchCommands.section(items: launchItems.items), allowsEmpty: true)
        registry.addSection(ClipboardCommands.section { [weak self] in
            self?.clipboardPanel.toggle()
        })
        registry.addSection(AppCommands.section { [weak self] in
            self?.settingsWindow.show()
        })
        return registry
    }

    /// ウィンドウの切り替えの一覧を開くか、選ぶ候補を進める。
    /// 呼んだコマンドのショートカットの修飾キー(⇧ を除く)を、離したら切り替えるキーにする
    private func stepWindowSwitcher(id: CommandID, backward: Bool) {
        let bindings = settings.keyBindings
        windowSwitcher.step(
            backward: backward,
            holding: bindings[id]?.menuModifierMask.subtracting(.shift) ?? [],
            nextKey: bindings[SwitcherCommands.next]?.displayString,
            previousKey: bindings[SwitcherCommands.previous]?.displayString
        )
    }

    /// アプリの一覧を変えたら、コマンドを差し替えて、メニューとホットキーを作り直す
    private func reloadLaunchCommands() {
        commands.replaceSection(at: launchSectionIndex, with: LaunchCommands.section(items: launchItems.items))
        menuBar?.rebuild()
        applyKeyBindings()
    }

    /// 起動したときに一覧へ足した新しい既定のアプリに、既定のショートカットを割り当てる。
    /// 利用者がその組み合わせをほかのコマンドに使っていれば、そちらを優先して割り当てない
    private func assignShortcutsToAddedDefaults() {
        for id in launchItems.addedDefaultIDs {
            guard settings.keyBindings[id] == nil,
                  let combo = LaunchCommands.defaultKeyBindings[id],
                  !settings.keyBindings.values.contains(combo)
            else { continue }
            settings.setKeyCombo(combo, for: id)
        }
    }

    /// クリップボードの履歴の設定を、見張りと保存期間に反映する
    private func applyClipboardSettings() {
        clipboardHistory.retention = settings.clipboardRetention
        if settings.clipboardHistoryEnabled {
            clipboardMonitor.start()
        } else {
            clipboardMonitor.stop()
        }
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

        var unavailable = Set<CommandID>()
        for command in commands.commands {
            guard let combo = bindings[command.id] else { continue }
            let id = command.id
            let registered = hotKeys.register(combo) { [weak self] in
                self?.commands.run(id)
            }
            if !registered { unavailable.insert(id) }
        }
        settings.unavailableCommands = unavailable
    }
}
