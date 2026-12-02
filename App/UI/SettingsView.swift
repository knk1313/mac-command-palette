import AppKit
import Carbon.HIToolbox
import SwiftUI

/// 設定画面。
struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    @ObservedObject var launchItems: LaunchItemStore
    @ObservedObject var clipboardHistory: ClipboardHistoryStore
    /// 設定画面に並べるコマンド。CommandRegistry の sections から、アプリの呼び出しを除いて作る
    let commandSections: [[CommandSummary]]
    /// ショートカットの入力を待っている間は true。その間はグローバルホットキーを止める
    let onRecordingChange: (Bool) -> Void

    @State private var recordingID: CommandID?
    @State private var keyMonitor: Any?
    @State private var isConfirmingReset = false
    @State private var isConfirmingClearHistory = false

    var body: some View {
        Form {
            Section {
                ForEach(Array(commandSections.enumerated()), id: \.offset) { _, section in
                    ForEach(section) { command in
                        shortcutRow(command)
                    }
                }
            } header: {
                Text("ショートカット")
            } footer: {
                HStack {
                    Text("ボタンを押してから、新しいキーの組み合わせを押します。⌃・⌥・⌘ のどれかを含めてください。esc で取り消します。")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("既定に戻す") { isConfirmingReset = true }
                }
            }
            .confirmationDialog(
                "ショートカットとアプリの一覧を既定に戻しますか？",
                isPresented: $isConfirmingReset
            ) {
                Button("既定に戻す", role: .destructive) { resetToDefaults() }
            } message: {
                Text("アプリの一覧は最初から入っているアプリだけになり、自分で足したアプリは外れます。")
            }

            Section {
                ForEach(launchItems.items) { item in
                    shortcutRow(CommandSummary(id: item.id, title: item.title), removable: true)
                }
                if launchItems.items.isEmpty {
                    Text("アプリがありません")
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("アプリの呼び出し")
            } footer: {
                HStack {
                    Text("ショートカットを押すと、アプリを前面に出します。起動していなければ起動します。")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("アプリを追加…") { addApplication() }
                }
            }

            Section("ウィンドウ") {
                LabeledContent("ウィンドウ間の余白") {
                    HStack(spacing: 6) {
                        TextField("余白", value: $settings.gap, format: .number)
                            .labelsHidden()
                            .multilineTextAlignment(.trailing)
                            .frame(width: 56)
                        Stepper("余白", value: $settings.gap, in: AppSettings.gapRange)
                            .labelsHidden()
                        Text("px")
                    }
                }
                Toggle(isOn: $settings.cycleWidths) {
                    Text("左半分・右半分を続けて押すと、幅を 1/2 → 1/3 → 2/3 と切り替える")
                }
            }

            Section {
                Toggle("コピーした文字を履歴に記録する", isOn: $settings.clipboardHistoryEnabled)
                Picker("残す期間", selection: $settings.clipboardRetention) {
                    ForEach(ClipboardRetention.allCases) { retention in
                        Text(retention.title).tag(retention)
                    }
                }
                LabeledContent("記録している件数") {
                    HStack(spacing: 8) {
                        Text("\(clipboardHistory.entries.count) 件")
                            .monospacedDigit()
                        Button("履歴を消去…") { isConfirmingClearHistory = true }
                            .disabled(clipboardHistory.entries.isEmpty)
                    }
                }
            } header: {
                Text("クリップボードの履歴")
            } footer: {
                Text("パスワード管理アプリからのコピーと、機密や一時的の印が付いたコピーは記録しません。ピン留めした項目は、期間を過ぎても残ります。")
                    .foregroundStyle(.secondary)
            }
            .confirmationDialog(
                "クリップボードの履歴をすべて消しますか？",
                isPresented: $isConfirmingClearHistory
            ) {
                Button("消去", role: .destructive) { clipboardHistory.removeAll() }
            } message: {
                Text("ピン留めした項目も消えます。元には戻せません。")
            }
        }
        .formStyle(.grouped)
        // コマンドが増えると画面に収まらないため、高さを抑えて Form の中をスクロールさせる。
        // 横に広く縦に短い大きさで開き、ウィンドウの端をドラッグして大きさを変えられる
        .frame(minWidth: 480, idealWidth: 600, maxWidth: .infinity,
               minHeight: 320, idealHeight: 420, maxHeight: .infinity)
        .onDisappear { stopRecording() }
    }

    private func shortcutRow(_ command: CommandSummary, removable: Bool = false) -> some View {
        let id = command.id
        return LabeledContent {
            HStack(spacing: 6) {
                Button {
                    recordingID == id ? stopRecording() : startRecording(id)
                } label: {
                    Text(label(for: id))
                        .monospacedDigit()
                        .frame(minWidth: 110)
                }
                Button {
                    settings.setKeyCombo(nil, for: id)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .help("ショートカットを外す")
                .opacity(settings.keyBindings[id] == nil ? 0 : 1)
                .disabled(settings.keyBindings[id] == nil)
                if removable {
                    Button {
                        removeApplication(id)
                    } label: {
                        Image(systemName: "minus.circle")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.borderless)
                    .help("一覧から外す")
                    .accessibilityLabel("\(command.title)を一覧から外す")
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(command.title)
                if settings.unavailableCommands.contains(id) {
                    Text("ほかのアプリが使用中のため登録できません")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
        }
    }

    private func label(for id: CommandID) -> String {
        if recordingID == id { return "キーを選択" }
        return settings.keyBindings[id]?.displayString ?? "なし"
    }

    // MARK: - アプリの一覧

    /// .app を選んで一覧に足し、続けてショートカットの入力を待つ
    private func addApplication() {
        stopRecording()
        let panel = NSOpenPanel()
        panel.title = "ショートカットで呼び出すアプリを選ぶ"
        panel.prompt = "追加"
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        guard panel.runModal() == .OK, let url = panel.url else { return }

        let name = FileManager.default.displayName(atPath: url.path)
        let title = name.hasSuffix(".app") ? String(name.dropLast(4)) : name
        let picked = LaunchItemList.makeItem(
            title: title,
            bundleID: Bundle(url: url)?.bundleIdentifier,
            path: url.path
        )
        let item = launchItems.add(picked)
        // すでに一覧にあったアプリなら、そちらのショートカットを入力し直す
        startRecording(item.id)
    }

    /// 一覧を先に戻してから、ショートカットを戻す。
    /// 戻したアプリのコマンドが登録されてからショートカットを割り当てるので、外していたアプリのキーも効く
    private func resetToDefaults() {
        stopRecording()
        launchItems.resetToDefaults()
        settings.resetKeyBindings()
    }

    private func removeApplication(_ id: CommandID) {
        if recordingID == id { stopRecording() }
        // 外したアプリのショートカットが残って、ほかのアプリに割り当てられなくならないよう消しておく
        settings.setKeyCombo(nil, for: id)
        launchItems.remove(id)
    }

    // MARK: - キーの入力

    private func startRecording(_ id: CommandID) {
        stopRecording()
        recordingID = id
        onRecordingChange(true)
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == UInt16(kVK_Escape) {
                stopRecording()
            } else if let combo = KeyCombo(event: event) {
                settings.setKeyCombo(combo, for: id)
                stopRecording()
            } else {
                NSSound.beep()
            }
            // 押したキーがほかの操作として扱われないよう、イベントは捨てる
            return nil
        }
    }

    private func stopRecording() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
        }
        keyMonitor = nil
        if recordingID != nil {
            recordingID = nil
            onRecordingChange(false)
        }
    }
}

/// 設定画面に並べるコマンドの ID と表示名
struct CommandSummary: Identifiable {
    let id: CommandID
    let title: String
}
