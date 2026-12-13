import CoreGraphics

/// 1 枚のウィンドウについて、このアプリが最後に動かしたときの記録。
struct WindowRecord: Equatable {
    /// 「元に戻す」の戻り先。古い順に並べ、最後が 1 つ前の frame
    var undoStack: [CGRect]
    /// 最後に動かしたあとの、実際の frame
    var applied: CGRect
    var action: SnapAction
    var cycleStep: Int
    /// 画面を移して保った配置(最大化など)。続けて画面を移しても同じ配置を保つために使う。
    /// action には押した操作を残し、幅の切り替えや「元に戻す」の判定をそちらで行う
    var layout: SnapLayout? = nil
}

/// 「元に戻す」と、幅の切り替えの判定。
enum SnapHistory {
    /// アプリが大きさを文字の幅などに合わせて丸めることがあるため、少しの差は同じとみなす
    static let tolerance: CGFloat = 2
    /// 形から配置を判定するときに許すずれ。文字の幅や行の高さで大きさを丸めるアプリや、
    /// 手でほぼいっぱいに広げたウィンドウも、最大化などとみなせるように広めにとる。
    /// 配置どうしの辺は数百 pt 離れているので、取り違えることはない
    static let layoutMatchTolerance: CGFloat = 40
    /// 戻り先を覚えておく数。超えたら古いものから捨てる
    static let undoLimit = 20

    /// ウィンドウが、このアプリが最後に置いた状態のままか
    static func isStillApplied(_ record: WindowRecord?, current: CGRect) -> Bool {
        guard let record else { return false }
        let a = record.applied
        return abs(a.minX - current.minX) <= tolerance
            && abs(a.minY - current.minY) <= tolerance
            && abs(a.width - current.width) <= tolerance
            && abs(a.height - current.height) <= tolerance
    }

    /// 動かしたあとに保存する、「元に戻す」の戻り先の列。
    ///
    /// このアプリで置いた状態から続けて動かすときは、今の frame を列に積む。
    /// そうすると、左半分 → 最大化 → 元に戻す、で左半分に戻り、もう一度元に戻すと最初の位置に戻る。
    /// 同じ操作を続けて押したとき(幅の切り替えなど)は積まない。押す前の frame に 1 回で戻る。
    /// 自分で動かしたあとなら、今の frame だけを新しい戻り先にする。
    static func undoStack(record: WindowRecord?, current: CGRect, action: SnapAction) -> [CGRect] {
        guard let record, isStillApplied(record, current: current) else { return [current] }
        if record.action == action { return record.undoStack }
        return Array((record.undoStack + [current]).suffix(undoLimit))
    }

    /// 「元に戻す」を押したときの戻り先と、そのあとに残す戻り先の列。戻り先がなければ nil。
    ///
    /// このアプリで置いた状態のままなら、1 つ前の frame に戻る。
    /// 自分で動かしたあとなら、このアプリで動かし始める前の frame に戻り、列を空にする。
    static func restoreStep(record: WindowRecord?, current: CGRect) -> (target: CGRect, remaining: [CGRect])? {
        guard let record, let last = record.undoStack.last, let first = record.undoStack.first else { return nil }
        guard isStillApplied(record, current: current) else { return (first, []) }
        return (last, Array(record.undoStack.dropLast()))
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

    /// 別の画面へ移すときに保つ配置。最大化・左右半分・1/4 に置いた状態でなければ nil。
    ///
    /// このアプリで置いた状態のままなら、そのときの配置を使う。大きさを文字の幅で丸めるアプリでは、
    /// 実際の frame が目標より小さくなり、形からは判定できないため。
    /// 記録がなければ(アプリを起動し直した、ほかの方法で置いたなど)、今の frame の形から判定する。
    /// 余白は今の設定の値と 0(macOS の「画面いっぱい」など)を試す。
    static func layoutToKeep(record: WindowRecord?, current: CGRect, visibleFrame: CGRect, gap: CGFloat) -> SnapLayout? {
        if let record, isStillApplied(record, current: current) {
            if let layout = record.layout { return layout }
            if LayoutCalculator.unitRect(for: record.action) != nil {
                return SnapLayout(action: record.action, cycleStep: record.cycleStep)
            }
        }
        return LayoutCalculator.matchingLayout(of: current, in: visibleFrame, gaps: [gap, 0], tolerance: layoutMatchTolerance)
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
