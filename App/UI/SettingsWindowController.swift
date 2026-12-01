import AppKit
import SwiftUI

/// 設定画面のウィンドウ。
///
/// メニューバー常駐アプリでは SwiftUI の Settings シーンを開く方法が限られるため、
/// SwiftUI のビューを NSWindow に入れて自分で開く。
@MainActor
final class SettingsWindowController {
    private let settings: AppSettings
    private let launchItems: LaunchItemStore
    private let clipboardHistory: ClipboardHistoryStore
    private let commands: CommandRegistry
    private let onRecordingChange: (Bool) -> Void
    private var window: NSWindow?

    init(
        settings: AppSettings,
        launchItems: LaunchItemStore,
        clipboardHistory: ClipboardHistoryStore,
        commands: CommandRegistry,
        onRecordingChange: @escaping (Bool) -> Void
    ) {
        self.settings = settings
        self.launchItems = launchItems
        self.clipboardHistory = clipboardHistory
        self.commands = commands
        self.onRecordingChange = onRecordingChange
    }

    func show() {
        let window = self.window ?? makeWindow()
        if self.window == nil {
            window.center()
            self.window = window
        }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        // アプリの呼び出しは、一覧を変えられる別の欄に並べる。ここにはそれ以外の、変わらないコマンドを並べる
        let sections = commands.sections
            .map { section in
                section
                    .filter { !LaunchItemList.isLaunchCommand($0.id) }
                    .map { CommandSummary(id: $0.id, title: $0.title) }
            }
            .filter { !$0.isEmpty }
        let view = SettingsView(
            settings: settings,
            launchItems: launchItems,
            clipboardHistory: clipboardHistory,
            commandSections: sections,
            onRecordingChange: onRecordingChange
        )
        let hosting = NSHostingController(rootView: view)
        // ビューの中身に合わせてウィンドウが伸びないよう、最小の大きさだけをビューから受け取る
        hosting.sizingOptions = [.minSize]
        let window = NSWindow(contentViewController: hosting)
        window.title = "Mac Command Palette の設定"
        window.styleMask = [.titled, .closable, .resizable]
        // 開いたときは横に広く縦に短い大きさにする。端をドラッグして変えられる
        window.setContentSize(NSSize(width: 600, height: 420))
        window.isReleasedWhenClosed = false
        return window
    }
}
