import AppKit
@preconcurrency import ScreenCaptureKit

/// 切り替えの一覧に出す、ウィンドウの縮小画像を ScreenCaptureKit で撮る。
///
/// 画面収録の許可がないときは何もしない(一覧はアプリのアイコンで代用する)。
/// ほかのデスクトップや最小化中のウィンドウは撮れないことがあり、そのときもアイコンのままにする。
@MainActor
final class WindowThumbnailLoader {
    private var task: Task<Void, Never>?

    /// 画面収録が許可されているか。許可のダイアログは出さない
    static var canCapture: Bool {
        CGPreflightScreenCaptureAccess()
    }

    /// ids の順に撮り、撮れたものから onImage に渡す。前の読み込みは止める
    func load(ids: [UInt32], maxSize: CGSize, onImage: @escaping @MainActor (UInt32, NSImage) -> Void) {
        cancel()
        guard Self.canCapture, !ids.isEmpty else { return }
        let scale = NSScreen.main?.backingScaleFactor ?? 2
        task = Task { @MainActor in
            guard let content = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false) else { return }
            let windows = Dictionary(content.windows.map { ($0.windowID, $0) }) { first, _ in first }
            for id in ids {
                guard !Task.isCancelled else { return }
                guard let window = windows[id], window.frame.width > 0, window.frame.height > 0 else { continue }

                let fit = min(maxSize.width / window.frame.width, maxSize.height / window.frame.height, 1)
                let configuration = SCStreamConfiguration()
                configuration.width = max(1, Int(window.frame.width * fit * scale))
                configuration.height = max(1, Int(window.frame.height * fit * scale))
                configuration.showsCursor = false
                configuration.ignoreShadowsSingleWindow = true
                let filter = SCContentFilter(desktopIndependentWindow: window)

                guard let image = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration),
                      !Task.isCancelled
                else { continue }
                onImage(id, NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height)))
            }
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
    }
}
