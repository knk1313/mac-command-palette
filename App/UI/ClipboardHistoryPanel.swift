import AppKit
import Carbon.HIToolbox
import SwiftUI

/// クリップボードの履歴のパネルで、検索の文字と選んでいる項目を持つ。
@MainActor
final class ClipboardPanelModel: ObservableObject {
    @Published var query = ""
    @Published var selectedID: UUID?
    /// パネルを開くたびに増やす。ビューはこれを見て、検索欄に入力の焦点を移す
    @Published var openCount = 0
}

/// クリップボードの履歴を選ぶパネル(Raycast のクリップボードの履歴に近い操作)。
///
/// 前面のアプリを切り替えない(nonactivating)パネルなので、閉じたあとの ⌘V は元のアプリに届く。
/// キーの操作は、パネルを開いている間だけ NSEvent のローカルモニタで受ける。
@MainActor
final class ClipboardHistoryPanelController {
    private let store: ClipboardHistoryStore
    private let monitor: ClipboardMonitor
    private let model = ClipboardPanelModel()
    private var panel: NSPanel?
    private var keyMonitor: Any?
    private var resignObserver: NSObjectProtocol?

    init(store: ClipboardHistoryStore, monitor: ClipboardMonitor) {
        self.store = store
        self.monitor = monitor
    }

    var isVisible: Bool { panel?.isVisible ?? false }

    /// 開いていれば閉じ、閉じていれば開く(同じショートカットで閉じられるように)
    func toggle() {
        isVisible ? close() : show()
    }

    func show() {
        store.prune()
        model.query = ""
        model.selectedID = visibleItems.first?.id
        model.openCount += 1

        let panel = self.panel ?? makePanel()
        self.panel = panel
        place(panel)
        panel.makeKeyAndOrderFront(nil)
        startKeyMonitor()
    }

    func close() {
        stopKeyMonitor()
        panel?.orderOut(nil)
    }

    private var visibleItems: [ClipboardEntry] {
        ClipboardHistoryList.displayed(store.entries, query: model.query)
    }

    private var selectedEntry: ClipboardEntry? {
        let items = visibleItems
        return items.first { $0.id == model.selectedID } ?? items.first
    }

    // MARK: - 使う

    /// 選んだ項目をクリップボードに入れる。paste が true なら、パネルを閉じてから前面のアプリに貼り付ける
    private func use(_ entry: ClipboardEntry, paste: Bool) {
        close()
        ClipboardPaster.copy(entry.text)
        // 自分で入れた内容を、新しいコピーとして記録し直さない。代わりに、使った項目を先頭へ移す
        monitor.skipCurrentChange()
        store.markUsed(entry.id)
        guard paste else { return }
        Task { @MainActor in
            // パネルが閉じて、キーの入力が元のアプリへ戻ってから送る
            try? await Task.sleep(for: .milliseconds(50))
            // アクセシビリティの許可がなければ貼り付けられない。クリップボードには入っているので、⌘V で貼れる
            if !ClipboardPaster.sendPasteKeystroke() { NSSound.beep() }
        }
    }

    private func moveSelection(by offset: Int) {
        model.selectedID = ClipboardHistoryList.movingSelection(selectedEntry?.id, by: offset, in: visibleItems)
    }

    private func togglePin(_ entry: ClipboardEntry) {
        store.togglePin(entry.id)
        model.selectedID = entry.id
    }

    /// 消したあとは、同じ位置にある次の項目を選ぶ
    private func remove(_ entry: ClipboardEntry) {
        let items = visibleItems
        let index = items.firstIndex { $0.id == entry.id } ?? 0
        store.remove(entry.id)
        let rest = visibleItems
        model.selectedID = rest.isEmpty ? nil : rest[min(index, rest.count - 1)].id
    }

    // MARK: - キーの操作

    private func startKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            return self.handle(event)
        }
    }

    private func stopKeyMonitor() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
        }
        keyMonitor = nil
    }

    /// 扱ったキーは nil を返して捨てる。それ以外は検索欄へ渡す
    private func handle(_ event: NSEvent) -> NSEvent? {
        guard let panel, event.window === panel else { return event }
        // 日本語入力の変換中は、矢印キーと return を変換の操作に使わせる
        if let editor = panel.firstResponder as? NSTextView, editor.hasMarkedText() {
            return event
        }
        let command = event.modifierFlags.intersection(.deviceIndependentFlagsMask).contains(.command)

        switch Int(event.keyCode) {
        case kVK_Escape:
            close()
        case kVK_DownArrow:
            moveSelection(by: 1)
        case kVK_UpArrow:
            moveSelection(by: -1)
        case kVK_Return, kVK_ANSI_KeypadEnter:
            guard let entry = selectedEntry else {
                NSSound.beep()
                return nil
            }
            // ⌘↩ はクリップボードに入れるだけで、貼り付けない
            use(entry, paste: !command)
        case kVK_ANSI_Period where command, kVK_ANSI_KeypadDecimal where command:
            if let entry = selectedEntry { togglePin(entry) }
        case kVK_Delete where command:
            if let entry = selectedEntry { remove(entry) }
        default:
            return event
        }
        return nil
    }

    // MARK: - パネル

    private func makePanel() -> NSPanel {
        let view = ClipboardHistoryView(store: store, model: model) { [weak self] entry in
            self?.use(entry, paste: true)
        }
        let panel = KeyablePanel(
            contentRect: NSRect(x: 0, y: 0, width: ClipboardHistoryView.size.width, height: ClipboardHistoryView.size.height),
            styleMask: [.nonactivatingPanel, .titled, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        let hosting = NSHostingController(rootView: view)
        // 大きさは固定なので、SwiftUI の側からウィンドウの大きさを変えさせない。
        // 変えさせると、最初のレイアウトのあとでタイトルバーの分だけ高くなり、初めて開いたときと位置がずれる
        hosting.sizingOptions = []
        panel.contentViewController = hosting
        // NSHostingController は最初のレイアウトまで大きさが 0 なので、ここで決めておく。
        // 決めないと、初めて開いたときだけ大きさ 0 として位置を計算し、画面の右へはみ出る
        panel.setContentSize(ClipboardHistoryView.size)
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            panel.standardWindowButton(button)?.isHidden = true
        }
        panel.isMovableByWindowBackground = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = false
        panel.isReleasedWhenClosed = false
        // どのデスクトップでも、フルスクリーンのアプリの上でも開く
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        // ほかのアプリやウィンドウを押したら閉じる
        resignObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification,
            object: panel,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
        return panel
    }

    /// マウスのある画面の、横は中央、縦は少し上に置く
    private func place(_ panel: NSPanel) {
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main else { return }
        let area = screen.visibleFrame
        let size = panel.frame.size
        let origin = NSPoint(
            x: area.midX - size.width / 2,
            y: area.minY + max(0, (area.height - size.height) * 0.7)
        )
        panel.setFrameOrigin(origin)
    }
}

/// 前面のアプリを切り替えずに、キーの入力を受けられるパネル
private final class KeyablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

/// クリップボードの履歴の一覧と、選んだ項目の中身。
struct ClipboardHistoryView: View {
    static let size = CGSize(width: 680, height: 420)

    @ObservedObject var store: ClipboardHistoryStore
    @ObservedObject var model: ClipboardPanelModel
    /// 項目をダブルクリックしたとき(貼り付ける)
    let onUse: @MainActor (ClipboardEntry) -> Void

    @FocusState private var isSearchFocused: Bool

    var body: some View {
        let items = ClipboardHistoryList.displayed(store.entries, query: model.query)
        let selected = items.first { $0.id == model.selectedID } ?? items.first

        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("コピーした内容を検索", text: $model.query)
                    .textFieldStyle(.plain)
                    .font(.title3)
                    .focused($isSearchFocused)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)

            Divider()

            if let selected {
                HStack(spacing: 0) {
                    list(items, selectedID: selected.id)
                        .frame(width: 300)
                    Divider()
                    preview(selected)
                }
            } else {
                Text(store.entries.isEmpty ? "まだ履歴がありません。文字をコピーすると、ここに並びます。" : "見つかりませんでした")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            Divider()
            footer
        }
        .frame(width: Self.size.width, height: Self.size.height)
        // タイトルバーは隠しているので、その分の余白を上に空けない
        .ignoresSafeArea()
        .onAppear { isSearchFocused = true }
        .onChange(of: model.openCount) { isSearchFocused = true }
        // 検索の文字を変えたら、いちばん上の項目を選ぶ
        .onChange(of: model.query) {
            model.selectedID = ClipboardHistoryList.displayed(store.entries, query: model.query).first?.id
        }
    }

    private func list(_ items: [ClipboardEntry], selectedID: UUID) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(items) { entry in
                        row(entry, isSelected: entry.id == selectedID)
                            .id(entry.id)
                            .onTapGesture(count: 2) { onUse(entry) }
                            .onTapGesture { model.selectedID = entry.id }
                    }
                }
                .padding(6)
            }
            // 矢印キーで選んだ項目が見えるように動かす
            .onChange(of: model.selectedID) { _, id in
                if let id { proxy.scrollTo(id) }
            }
        }
    }

    private func row(_ entry: ClipboardEntry, isSelected: Bool) -> some View {
        HStack(spacing: 6) {
            Text(ClipboardHistoryList.summary(of: entry.text))
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 4)
            if entry.isPinned {
                Image(systemName: "pin.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("ピン留め")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(isSelected ? Color.accentColor.opacity(0.25) : Color.clear, in: RoundedRectangle(cornerRadius: 6))
        .contentShape(Rectangle())
    }

    private func preview(_ entry: ClipboardEntry) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                Text(entry.text)
                    .font(.system(.body, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .padding(12)
            }
            Divider()
            VStack(alignment: .leading, spacing: 4) {
                LabeledContent("コピー元", value: appName(entry.sourceBundleID))
                LabeledContent("日時") {
                    Text(entry.copiedAt, format: .dateTime.month().day().hour().minute())
                }
                LabeledContent("文字数", value: "\(entry.text.count)")
            }
            .font(.caption)
            .padding(12)
        }
    }

    private var footer: some View {
        HStack(spacing: 14) {
            hint("↩", "貼り付け")
            hint("⌘↩", "コピーだけ")
            hint("⌘.", "ピン留め")
            hint("⌘⌫", "削除")
            hint("esc", "閉じる")
            Spacer()
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    private func hint(_ key: String, _ label: String) -> some View {
        HStack(spacing: 4) {
            Text(key).fontWeight(.semibold)
            Text(label)
        }
    }

    /// バンドル ID からアプリの表示名を探す。見つからなければバンドル ID をそのまま出す
    private func appName(_ bundleID: String?) -> String {
        guard let bundleID else { return "不明" }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return bundleID }
        let name = FileManager.default.displayName(atPath: url.path)
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }
}
