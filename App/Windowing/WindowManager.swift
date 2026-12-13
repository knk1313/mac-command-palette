import AppKit

/// 操作を受けて、前面のウィンドウを動かす。
///
/// 画面の情報を AX 座標に直し、純粋関数(ScreenResolver・LayoutCalculator・SnapHistory)で
/// 目標の frame を計算してから AXWindow に渡す。
@MainActor
final class WindowManager {
    /// 権限がないのに操作されたときに呼ぶ
    var onPermissionMissing: () -> Void = {}

    private let settings: AppSettings
    private let history = WindowHistory()

    init(settings: AppSettings) {
        self.settings = settings
    }

    func perform(_ action: SnapAction) {
        guard AccessibilityPermission.isGranted else {
            onPermissionMissing()
            return
        }
        // 操作できないウィンドウ(フルスクリーン、最小化中、固定サイズなど)は何もしない
        guard let window = AXWindow.focused(),
              window.canBeArranged,
              let current = window.frame
        else { return }

        let displays = Self.currentDisplays()
        guard let index = ScreenResolver.displayIndex(for: current, in: displays) else { return }

        let key = WindowKey(element: window.element)
        let record = history.record(for: key)

        if action == .restore {
            restore(window, key: key, record: record, current: current, displays: displays)
            return
        }

        guard let plan = plan(action, current: current, record: record, displays: displays, index: index) else { return }
        guard let actual = window.setFrame(plan.target, keepingInside: plan.bounds) else { return }

        history.save(
            WindowRecord(
                undoStack: SnapHistory.undoStack(record: record, current: current, action: action),
                applied: actual,
                action: action,
                cycleStep: plan.cycleStep,
                layout: plan.keptLayout
            ),
            for: key
        )
    }

    // MARK: - 計算

    private struct Plan {
        var target: CGRect
        /// はみ出したときに収める領域
        var bounds: CGRect
        var cycleStep = 0
        /// 画面を移して保った配置。記録に残し、続けて画面を移しても同じ配置を保てるようにする
        var keptLayout: SnapLayout?
    }

    private func plan(
        _ action: SnapAction,
        current: CGRect,
        record: WindowRecord?,
        displays: [DisplayArea],
        index: Int
    ) -> Plan? {
        let visible = displays[index].visibleFrame

        switch action {
        case .restore:
            return nil

        case .center:
            return Plan(target: LayoutCalculator.centered(current.size, in: visible), bounds: visible)

        case .previousDisplay, .nextDisplay:
            let direction: ScreenResolver.Direction = action == .nextDisplay ? .next : .previous
            guard let destination = ScreenResolver.adjacentDisplayIndex(from: index, in: displays, direction: direction) else { return nil }
            let bounds = displays[destination].visibleFrame
            // 最大化・左右半分・1/4 のウィンドウは、移した先の画面で同じ配置を計算し直す。
            // 比率で拡大・縮小すると、余白の幅や丸めの差で、その画面で置いたときと合わなくなるため
            let gap = CGFloat(settings.gap)
            if let layout = SnapHistory.layoutToKeep(record: record, current: current, visibleFrame: visible, gap: gap),
               let target = LayoutCalculator.targetFrame(for: layout.action, in: bounds, gap: gap, cycleStep: layout.cycleStep) {
                return Plan(target: target, bounds: bounds, keptLayout: layout)
            }
            return Plan(target: LayoutCalculator.move(current, from: visible, to: bounds), bounds: bounds)

        case .leftHalf, .rightHalf, .maximize, .topLeft, .topRight, .bottomLeft, .bottomRight:
            let step = SnapHistory.cycleStep(
                for: action,
                record: record,
                current: current,
                cycleEnabled: settings.cycleWidths
            )
            guard let target = LayoutCalculator.targetFrame(
                for: action,
                in: visible,
                gap: CGFloat(settings.gap),
                cycleStep: step
            ) else { return nil }
            return Plan(target: target, bounds: visible, cycleStep: step)
        }
    }

    /// 1 つ前の状態に戻す。さらに前の戻り先が残っていれば、続けて押すとそこへ戻る
    private func restore(_ window: AXWindow, key: WindowKey, record: WindowRecord?, current: CGRect, displays: [DisplayArea]) {
        guard let step = SnapHistory.restoreStep(record: record, current: current) else { return }
        // 元の位置にそのまま戻す。画面の内側に収める補正はかけない(Dock の裏にかかっていた位置なども再現する)
        let target = SnapHistory.restoredFrame(step.target, displays: displays)
        let actual = window.setFrame(target, keepingInside: nil)

        guard let actual, !step.remaining.isEmpty else {
            history.remove(key)
            return
        }
        history.save(WindowRecord(undoStack: step.remaining, applied: actual, action: .restore, cycleStep: 0), for: key)
    }

    /// 接続されているディスプレイを AX 座標で返す。
    static func currentDisplays() -> [DisplayArea] {
        let screens = NSScreen.screens
        // screens[0] はメニューバーのあるメイン画面で、AX 座標の原点がある
        guard let primary = screens.first else { return [] }
        let height = primary.frame.height
        return screens.map { screen in
            DisplayArea(
                frame: CoordinateConverter.axRect(fromCocoa: screen.frame, primaryScreenHeight: height),
                visibleFrame: CoordinateConverter.axRect(fromCocoa: screen.visibleFrame, primaryScreenHeight: height)
            )
        }
    }
}
