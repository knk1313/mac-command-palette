import AppKit
import Carbon.HIToolbox
import SwiftUI

/// 設定画面。
struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    /// 設定画面に並べるコマンド。CommandRegistry の sections から作る
    let commandSections: [[CommandSummary]]
    /// ショートカットの入力を待っている間は true。その間はグローバルホットキーを止める
    let onRecordingChange: (Bool) -> Void

    @State private var recordingID: CommandID?
    @State private var keyMonitor: Any?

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
                    Button("既定に戻す") { settings.resetKeyBindings() }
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
        }
        .formStyle(.grouped)
        // コマンドが増えると画面に収まらないため、高さを固定して Form の中をスクロールさせる
        .frame(width: 480, height: 600)
        .onDisappear { stopRecording() }
    }

    private func shortcutRow(_ command: CommandSummary) -> some View {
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
        if recordingID == id { return "キーを押してください" }
        return settings.keyBindings[id]?.displayString ?? "なし"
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
