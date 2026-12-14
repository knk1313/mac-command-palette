import AppKit
import SwiftUI

/// アクセシビリティの許可を案内するウィンドウ。
///
/// 表示している間だけ 1 秒ごとに権限を確かめ、許可されたら自動で閉じる。
@MainActor
final class PermissionWindowController {
    var onGranted: () -> Void = {}

    private var window: NSWindow?
    private var timer: Timer?
    private var closeObserver: NSObjectProtocol?

    func show() {
        let window = self.window ?? makeWindow()
        if self.window == nil {
            window.center()
            self.window = window
        }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        startPolling()
    }

    private func makeWindow() -> NSWindow {
        let view = PermissionView(openSettings: AccessibilityPermission.requestAndOpenSystemSettings)
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.title = "Mac Command Palette"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        closeObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification,
            object: window,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.stopPolling() }
        }
        return window
    }

    private func startPolling() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkPermission() }
        }
    }

    private func stopPolling() {
        timer?.invalidate()
        timer = nil
    }

    private func checkPermission() {
        guard AccessibilityPermission.isGranted else { return }
        stopPolling()
        window?.close()
        onGranted()
    }
}

private struct PermissionView: View {
    let openSettings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("アクセシビリティの許可が必要です", systemImage: "hand.raised.fill")
                .font(.headline)

            Text("Mac Command Palette は、前面のウィンドウの位置と大きさを変えるために、macOS のアクセシビリティ機能を使います。")
                .fixedSize(horizontal: false, vertical: true)

            Text("「システム設定を開く」を押し、「プライバシーとセキュリティ」→「アクセシビリティ」で Mac Command Palette をオンにしてください。許可すると、アプリを再起動しなくてもそのまま使えます。")
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(.secondary)

            HStack {
                ProgressView().controlSize(.small)
                Text("許可を待っています")
                    .foregroundStyle(.secondary)
                Spacer()
                Button("システム設定を開く", action: openSettings)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 440)
    }
}
