import AppKit
import SwiftUI

/// 設定画面のウィンドウ。
///
/// メニューバー常駐アプリでは SwiftUI の Settings シーンを開く方法が限られるため、
/// SwiftUI のビューを NSWindow に入れて自分で開く。
@MainActor
final class SettingsWindowController {
    private let settings: AppSettings
    private let commands: CommandRegistry
    private let onRecordingChange: (Bool) -> Void
    private var window: NSWindow?

    init(settings: AppSettings, commands: CommandRegistry, onRecordingChange: @escaping (Bool) -> Void) {
        self.settings = settings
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
        let sections = commands.sections.map { section in
            section.map { CommandSummary(id: $0.id, title: $0.title) }
        }
        let view = SettingsView(settings: settings, commandSections: sections, onRecordingChange: onRecordingChange)
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.title = "mac-command-palette の設定"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        return window
    }
}
