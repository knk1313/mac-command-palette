import Combine
import Foundation
import os

/// クリップボードの履歴。Application Support の JSON ファイルに保存する。
///
/// 履歴は大きくなりうるので UserDefaults には入れない。ファイルは本人だけが読める権限(0600)で書く。
/// 暗号化はしていない。パスワードなどは、そもそも記録しない(ClipboardHistoryList.shouldRecord)。
@MainActor
final class ClipboardHistoryStore: ObservableObject {
    private static let logger = Logger(subsystem: "dev.local.mac-command-palette", category: "ClipboardHistory")

    /// 新しくコピーした順(先頭が最新)
    @Published private(set) var entries: [ClipboardEntry] {
        didSet { scheduleSave() }
    }

    /// 履歴を残す期間。変えると、すぐに古い項目を消す
    var retention: ClipboardRetention {
        didSet { prune() }
    }

    private let fileURL: URL
    private var saveTimer: Timer?

    init(retention: ClipboardRetention, fileURL: URL = ClipboardHistoryStore.defaultFileURL) {
        self.retention = retention
        self.fileURL = fileURL
        let saved = (try? Data(contentsOf: fileURL)).flatMap(ClipboardHistoryList.decode) ?? []
        entries = ClipboardHistoryList.pruned(saved, now: Date(), retention: retention)
    }

    /// ~/Library/Application Support/<バンドル ID>/ClipboardHistory.json
    nonisolated static var defaultFileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        let folder = Bundle.main.bundleIdentifier ?? "dev.local.mac-command-palette"
        return base.appendingPathComponent(folder, isDirectory: true).appendingPathComponent("ClipboardHistory.json")
    }

    func record(_ text: String, source: String?) {
        let added = ClipboardHistoryList.adding(text, source: source, at: Date(), to: entries)
        entries = ClipboardHistoryList.pruned(added, now: Date(), retention: retention)
    }

    func markUsed(_ id: UUID) {
        entries = ClipboardHistoryList.markingUsed(id, at: Date(), in: entries)
    }

    func togglePin(_ id: UUID) {
        entries = ClipboardHistoryList.togglingPin(id, in: entries)
    }

    func remove(_ id: UUID) {
        entries.removeAll { $0.id == id }
    }

    /// ピン留めした項目も含めて、すべて消す
    func removeAll() {
        entries = []
    }

    /// 保存期間を過ぎた項目を消す。パネルを開くたびにも呼ぶ
    func prune() {
        let pruned = ClipboardHistoryList.pruned(entries, now: Date(), retention: retention)
        if pruned != entries { entries = pruned }
    }

    /// 書き込みを待っていれば、すぐに書く(終了するとき)
    func saveNow() {
        guard saveTimer != nil else { return }
        saveTimer?.invalidate()
        saveTimer = nil
        save()
    }

    /// コピーが続いたときに毎回ファイルを書かないよう、少し待ってからまとめて書く
    private func scheduleSave() {
        saveTimer?.invalidate()
        saveTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.saveTimer = nil
                self?.save()
            }
        }
    }

    private func save() {
        guard let data = ClipboardHistoryList.encode(entries) else { return }
        let manager = FileManager.default
        let folder = fileURL.deletingLastPathComponent()
        do {
            try manager.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try data.write(to: fileURL, options: .atomic)
            try manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
        } catch {
            Self.logger.error("クリップボードの履歴を保存できませんでした: \(error.localizedDescription)")
        }
    }
}
