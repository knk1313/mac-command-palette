import CoreGraphics

/// 1 枚のウィンドウについて、このアプリが最後に動かしたときの記録。
struct WindowRecord: Equatable {
    /// このアプリで動かし始める前の frame。「元に戻す」でここへ戻す
    var original: CGRect
    /// 最後に動かしたあとの、実際の frame
    var applied: CGRect
    var action: SnapAction
    var cycleStep: Int
}

/// 「元に戻す」と、幅の切り替えの判定。
enum SnapHistory {
    /// アプリが大きさを文字の幅などに合わせて丸めることがあるため、少しの差は同じとみなす
    static let tolerance: CGFloat = 2

    /// ウィンドウが、このアプリが最後に置いた状態のままか
    static func isStillApplied(_ record: WindowRecord?, current: CGRect) -> Bool {
        guard let record else { return false }
        let a = record.applied
        return abs(a.minX - current.minX) <= tolerance
            && abs(a.minY - current.minY) <= tolerance
            && abs(a.width - current.width) <= tolerance
            && abs(a.height - current.height) <= tolerance
    }

    /// 「元に戻す」の戻り先として保存する frame。
    ///
    /// このアプリで置いた状態から続けて動かすときは、最初の記録を残す。
    /// そうすると、左半分 → 最大化 → 元に戻す、で最初の位置に戻る。
    /// 自分で動かしたあとなら、今の frame を新しい戻り先にする。
    static func originalFrame(record: WindowRecord?, current: CGRect) -> CGRect {
        if let record, isStillApplied(record, current: current) {
            return record.original
        }
        return current
    }

    /// 「元に戻す」で置く frame。
    ///
    /// 元の frame がどれかの画面と重なっていれば、そのまま返す。Dock の裏にかかっていたり、
    /// 画面の端から少し出ていたりしても、利用者が置いた位置なので直さない。
    /// どの画面とも重ならない(そのディスプレイが外された)ときだけ、いちばん近い画面の内側に収める。
    static func restoredFrame(_ original: CGRect, displays: [DisplayArea]) -> CGRect {
        if displays.contains(where: { $0.frame.intersects(original) }) {
            return original
        }
        guard let index = ScreenResolver.displayIndex(for: original, in: displays) else { return original }
        return LayoutCalculator.clamp(original, into: displays[index].visibleFrame)
    }

    /// 幅の切り替えの段階(0: 1/2、1: 1/3、2: 2/3)。
    ///
    /// 同じウィンドウで同じ操作を続けて押し、その間にウィンドウが動かされていなければ次の段階へ進む。
    static func cycleStep(for action: SnapAction, record: WindowRecord?, current: CGRect, cycleEnabled: Bool) -> Int {
        guard cycleEnabled,
              action.cyclesWidth,
              let record,
              record.action == action,
              isStillApplied(record, current: current)
        else { return 0 }
        return (record.cycleStep + 1) % LayoutCalculator.widthCycle.count
    }
}
