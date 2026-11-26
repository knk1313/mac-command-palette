import AppKit

/// アプリを前面に出す。起動していなければ起動する。
///
/// NSWorkspace で開き直すので、ウィンドウを全部閉じていたアプリでも、
/// Dock のアイコンを押したときと同じく新しいウィンドウが出る。隠していたアプリは表示する。
@MainActor
enum AppLauncher {
    static func open(_ item: LaunchItem) {
        guard let url = applicationURL(for: item) else {
            NSSound.beep()
            return
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: configuration) { _, error in
            if error != nil {
                Task { @MainActor in NSSound.beep() }
            }
        }
    }

    /// 起動中のアプリ → バンドル ID → 保存したパスの順に探す。
    /// バンドル ID を先にするので、アプリを別の場所へ移しても見つかる
    private static func applicationURL(for item: LaunchItem) -> URL? {
        let workspace = NSWorkspace.shared
        let path = item.path.map { URL(fileURLWithPath: $0).standardizedFileURL.path }
        let running = workspace.runningApplications.first { app in
            if let id = app.bundleIdentifier, item.bundleIDs.contains(id) { return true }
            return path != nil && app.bundleURL?.standardizedFileURL.path == path
        }
        if let url = running?.bundleURL { return url }
        if let url = item.bundleIDs.lazy.compactMap(workspace.urlForApplication(withBundleIdentifier:)).first {
            return url
        }
        guard let path, FileManager.default.fileExists(atPath: path) else { return nil }
        return URL(fileURLWithPath: path)
    }
}
