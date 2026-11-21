import AppKit
import Carbon.HIToolbox
import SwiftUI

/// 設定画面。
struct SettingsView: View {
    @ObservedObject var settings: AppSettings
    /// ショートカットの入力を待っている間は true。その間はグローバルホットキーを止める
    let onRecordingChange: (Bool) -> Void

    @State private var recordingAction: SnapAction?
    @State private var keyMonitor: Any?

    var body: some View {
        Form {
            Section {
                ForEach(Array(SnapAction.groups.enumerated()), id: \.offset) { _, group in
                    ForEach(group, id: \.self) { action in
                        shortcutRow(action)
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
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
        .onDisappear { stopRecording() }
    }

    private func shortcutRow(_ action: SnapAction) -> some View {
        LabeledContent {
            HStack(spacing: 6) {
                Button {
                    recordingAction == action ? stopRecording() : startRecording(action)
                } label: {
                    Text(label(for: action))
                        .monospacedDigit()
                        .frame(minWidth: 110)
                }
                Button {
                    settings.setKeyCombo(nil, for: action)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .help("ショートカットを外す")
                .opacity(settings.keyBindings[action] == nil ? 0 : 1)
                .disabled(settings.keyBindings[action] == nil)
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(action.title)
                if settings.unavailableActions.contains(action) {
                    Text("ほかのアプリが使用中のため登録できません")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
        }
    }

    private func label(for action: SnapAction) -> String {
        if recordingAction == action { return "キーを押してください" }
        return settings.keyBindings[action]?.displayString ?? "なし"
    }

    // MARK: - キーの入力

    private func startRecording(_ action: SnapAction) {
        stopRecording()
        recordingAction = action
        onRecordingChange(true)
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == UInt16(kVK_Escape) {
                stopRecording()
            } else if let combo = KeyCombo(event: event) {
                settings.setKeyCombo(combo, for: action)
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
        if recordingAction != nil {
            recordingAction = nil
            onRecordingChange(false)
        }
    }
}
