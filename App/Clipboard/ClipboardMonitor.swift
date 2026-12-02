import AppKit

/// クリップボードの変化を見張り、コピーされた文字を知らせる。
///
/// macOS にはクリップボードの変化を知らせる仕組みがないため、changeCount を 0.5 秒ごとに確かめる
/// (Raycast や Maccy などのクリップボードの履歴のアプリと同じやり方)。changeCount を読むだけなので軽い。
@MainActor
final class ClipboardMonitor {
    /// nspasteboard.org の取り決めで、コピー元のアプリのバンドル ID を入れる種類
    static let sourceType = NSPasteboard.PasteboardType("org.nspasteboard.source")

    /// コピーされた文字と、コピー元のアプリのバンドル ID
    var onCopy: ((String, String?) -> Void)?

    private let pasteboard = NSPasteboard.general
    private var lastChangeCount: Int
    private var timer: Timer?

    init() {
        lastChangeCount = NSPasteboard.general.changeCount
    }

    var isRunning: Bool { timer != nil }

    func start() {
        guard timer == nil else { return }
        // 止めていた間のコピーは記録しない
        lastChangeCount = pasteboard.changeCount
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.check() }
        }
        // メニューを開いている間(イベントトラッキング中)も確かめられるよう、common モードで動かす
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    /// このアプリが書き込んだ変化を、記録しないで読み飛ばす
    func skipCurrentChange() {
        lastChangeCount = pasteboard.changeCount
    }

    private func check() {
        let changeCount = pasteboard.changeCount
        guard changeCount != lastChangeCount else { return }
        lastChangeCount = changeCount

        let types = pasteboard.types?.map(\.rawValue) ?? []
        let source = sourceBundleID()
        var ignored = ClipboardHistoryList.ignoredBundleIDs
        if let own = Bundle.main.bundleIdentifier { ignored.insert(own) }
        guard ClipboardHistoryList.shouldRecord(types: types, sourceBundleID: source, ignoredBundleIDs: ignored),
              let text = ClipboardHistoryList.recordableText(pasteboard.string(forType: .string))
        else { return }
        onCopy?(text, source)
    }

    /// コピー元のアプリ。クリップボードに書いてあればそれを、なければ今の前面のアプリを使う。
    /// 0.5 秒ごとに確かめるので、コピーした直後にアプリを切り替えると、切り替えた先のアプリになることがある
    private func sourceBundleID() -> String? {
        if let marked = pasteboard.string(forType: Self.sourceType), !marked.isEmpty {
            return marked
        }
        return NSWorkspace.shared.frontmostApplication?.bundleIdentifier
    }
}
