import CoreGraphics

/// 目標の frame を AX の位置・大きさ操作でウィンドウへ反映する手順。
///
/// 解像度や配置の異なるディスプレイ間を移すとき、macOS や対象アプリの制約で
/// 1 回の設定だけでは位置や大きさが元の画面の枠に制限されることがあるため、
/// 縮小の先出しと、目標に届かなかったときの再適用を行う。
enum FrameApplier {
    /// 目標の frame を反映し、最終的な実際の frame を返す。
    ///
    /// - Parameters:
    ///   - target: 目標の frame(AX 座標)
    ///   - bounds: 最小サイズなどではみ出したときに収める領域。nil なら補正しない
    ///   - tolerance: 目標に届いたとみなす許容誤差
    ///   - readFrame: 現在の実際の frame を読むクロージャ
    ///   - setPosition: 位置を設定するクロージャ
    ///   - setSize: 大きさを設定するクロージャ
    static func apply(
        target: CGRect,
        keepingInside bounds: CGRect?,
        tolerance: CGFloat = SnapHistory.tolerance,
        readFrame: () -> CGRect?,
        setPosition: (CGPoint) -> Void,
        setSize: (CGSize) -> Void
    ) -> CGRect? {
        let target = target.standardized

        // 1. 目標より大きい辺があれば先に縮める。
        //    大きい画面から小さい画面へ移すとき、縮める前に位置を動かすと
        //    macOS が画面の境界で位置を止めてしまうことがあるため。
        if let current = readFrame()?.standardized,
           target.width < current.width || target.height < current.height {
            setSize(CGSize(
                width: min(current.width, target.width),
                height: min(current.height, target.height)
            ))
        }

        // 2. 位置 → 大きさ → 位置の順に設定する。
        //    先に位置を移してから大きさを変え、大きさ変更でずれた位置を最後に戻す。
        setPosition(target.origin)
        setSize(target.size)
        setPosition(target.origin)

        // 3. 1 回目の setPosition が画面の段差やメニューバーで止められていた場合、
        //    1 回目の setSize は元の画面の大きさや途中の位置で制限されたままになり、
        //    2 回目の setPosition で移動先へ移ったあとに最大サイズにならないことがある。
        //    移動先へ移った状態で目標とずれていれば、もう一度位置と大きさを合わせ直す。
        if let actual = readFrame()?.standardized, !matches(actual, target: target, tolerance: tolerance) {
            if abs(actual.minX - target.minX) > tolerance || abs(actual.minY - target.minY) > tolerance {
                setPosition(target.origin)
            }
            setSize(target.size)
            setPosition(target.origin)
        }

        // 4. 最小サイズなどで目標より大きくなり bounds からはみ出していれば、内側へ収める。
        guard let actual = readFrame() else { return nil }
        guard let bounds else { return actual }
        let corrected = LayoutCalculator.clamp(actual, into: bounds)
        guard corrected.origin != actual.origin else { return actual }
        setPosition(corrected.origin)
        return readFrame()
    }

    private static func matches(_ actual: CGRect, target: CGRect, tolerance: CGFloat) -> Bool {
        abs(actual.minX - target.minX) <= tolerance
            && abs(actual.minY - target.minY) <= tolerance
            && abs(actual.width - target.width) <= tolerance
            && abs(actual.height - target.height) <= tolerance
    }
}
