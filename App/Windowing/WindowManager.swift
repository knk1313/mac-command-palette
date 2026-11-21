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
            restore(window, key: key, record: record, displays: displays, fallback: index)
            return
        }

        guard let plan = plan(action, current: current, record: record, displays: displays, index: index) else { return }
        guard let actual = window.setFrame(plan.target, keepingInside: plan.bounds) else { return }

        history.save(
            WindowRecord(
                original: SnapHistory.originalFrame(record: record, current: current),
                applied: actual,
                action: action,
                cycleStep: plan.cycleStep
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

    private func restore(_ window: AXWindow, key: WindowKey, record: WindowRecord?, displays: [DisplayArea], fallback: Int) {
        guard let original = record?.original else { return }
        // 元の frame がある画面に収める。その画面が外されていたら今の画面に収める
        let index = ScreenResolver.displayIndex(for: original, in: displays) ?? fallback
        window.setFrame(original, keepingInside: displays[index].visibleFrame)
        history.remove(key)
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
