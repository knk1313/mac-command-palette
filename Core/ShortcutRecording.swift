import Combine
import Foundation

/// 設定画面で、ショートカットの入力を待っているコマンド。
///
/// 待っている間はグローバルホットキーを止めるので、待ったまま利用者がほかのアプリへ移ると、
/// どのショートカットも効かなくなる。それを防ぐため、stopOn の通知(アプリが前面から外れた)で入力をやめる。
@MainActor
final class ShortcutRecording: ObservableObject {
    /// 入力を待っているコマンド。待っていなければ nil
    @Published private(set) var commandID: CommandID?

    /// 待ち始めたら true、やめたら false を渡す
    private let onChange: (Bool) -> Void
    private var cleanUp: (() -> Void)?
    private var stopRequest: AnyCancellable?

    init(stopOn name: Notification.Name, center: NotificationCenter = .default, onChange: @escaping (Bool) -> Void) {
        self.onChange = onChange
        stopRequest = center.publisher(for: name).sink { [weak self] _ in
            self?.stop()
        }
    }

    /// 入力を待ち始める。cleanUp は、やめたときに 1 回だけ呼ぶ(キーの見張りを外すなど)
    func start(_ id: CommandID, cleanUp: @escaping () -> Void) {
        stop()
        commandID = id
        self.cleanUp = cleanUp
        onChange(true)
    }

    func stop() {
        guard commandID != nil else { return }
        commandID = nil
        cleanUp?()
        cleanUp = nil
        onChange(false)
    }
}
