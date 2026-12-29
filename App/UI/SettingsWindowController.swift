import AppKit
import MacSettingsUI
import SwiftUI

/// 設定画面を組み立てて、共通のウィンドウ(SettingsWindow)で開く。
@MainActor
final class SettingsWindowController {
    private let settings: AppSettings
    private let launchItems: LaunchItemStore
    private let clipboardHistory: ClipboardHistoryStore
    private let commands: CommandRegistry
    /// ショートカットの入力を待っている間は、グローバルホットキーを止める。ほかのアプリへ移ったら入力をやめる
    private let recording: ShortcutRecording
    // 開いたときは横に広く縦に短い大きさにする。端をドラッグして変えられる
    private lazy var window = SettingsWindow(
        title: "Mac Command Palette の設定", size: NSSize(width: 600, height: 420)
    ) { [unowned self] in makeView() }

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
        recording = ShortcutRecording(stopOn: NSApplication.didResignActiveNotification, onChange: onRecordingChange)
    }

    func show() { window.show() }

    private func makeView() -> SettingsView {
        // アプリの呼び出しは、一覧を変えられる別の欄に並べる。ここにはそれ以外の、変わらないコマンドを並べる
        let sections = commands.sections
            .map { section in
                section
                    .filter { !LaunchItemList.isLaunchCommand($0.id) }
                    .map { CommandSummary(id: $0.id, title: $0.title) }
            }
            .filter { !$0.isEmpty }
        return SettingsView(
            settings: settings,
            launchItems: launchItems,
            clipboardHistory: clipboardHistory,
            commandSections: sections,
            recording: recording
        )
    }
}
