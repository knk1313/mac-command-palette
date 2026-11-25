import AppKit

/// アプリを前面に出す。起動していなければ起動する。
///
/// NSWorkspace で開き直すので、ウィンドウを全部閉じていたアプリでも、
/// Dock のアイコンを押したときと同じく新しいウィンドウが出る。隠していたアプリは表示する。
@MainActor
enum AppLauncher {
    /// bundleIDs は候補を先に書いた順に探す。同じアプリで ID が版によって違うときに複数書く
    static func open(bundleIDs: [String]) {
        let workspace = NSWorkspace.shared
        let running = workspace.runningApplications.first { app in
            app.bundleIdentifier.map(bundleIDs.contains) ?? false
        }
        let url = running?.bundleURL ?? bundleIDs.lazy.compactMap(workspace.urlForApplication(withBundleIdentifier:)).first
        guard let url else {
            NSSound.beep()
            return
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        workspace.openApplication(at: url, configuration: configuration) { _, error in
            if error != nil {
                Task { @MainActor in NSSound.beep() }
            }
        }
    }
}
