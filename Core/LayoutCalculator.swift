import CoreGraphics

/// ウィンドウに対する操作。
enum SnapAction: String, CaseIterable, Codable {
    case leftHalf
    case rightHalf
    case maximize
    case restore
    case topLeft
    case topRight
    case bottomLeft
    case bottomRight
    case center
    case previousDisplay
    case nextDisplay

    /// 続けて押したときに幅を 1/2 → 1/3 → 2/3 と切り替える操作か
    var cyclesWidth: Bool {
        self == .leftHalf || self == .rightHalf
    }
}

/// 画面を 0〜1 の割合で表した長方形。y は上端が 0(AX 座標と同じ向き)。
struct UnitRect: Equatable {
    var minX: CGFloat
    var maxX: CGFloat
    var minY: CGFloat
    var maxY: CGFloat

    static let full = UnitRect(minX: 0, maxX: 1, minY: 0, maxY: 1)
}

/// 画面に対する割合で決まる配置(最大化・左右半分・1/4)と、その幅の段階。
struct SnapLayout: Equatable {
    var action: SnapAction
    var cycleStep: Int = 0
}

/// 画面の領域と操作から、ウィンドウの目標の frame を計算する。座標はすべて AX 座標。
enum LayoutCalculator {
    /// 続けて押したときの幅の順番
    static let widthCycle: [CGFloat] = [1.0 / 2, 1.0 / 3, 2.0 / 3]

    /// 画面に対する割合で決まる操作の領域。restore・center・ディスプレイ移動は割合で決まらないので nil。
    static func unitRect(for action: SnapAction, cycleStep: Int = 0) -> UnitRect? {
        let count = widthCycle.count
        let width = widthCycle[((cycleStep % count) + count) % count]
        return switch action {
        case .leftHalf:    UnitRect(minX: 0, maxX: width, minY: 0, maxY: 1)
        case .rightHalf:   UnitRect(minX: 1 - width, maxX: 1, minY: 0, maxY: 1)
        case .maximize:    .full
        case .topLeft:     UnitRect(minX: 0, maxX: 0.5, minY: 0, maxY: 0.5)
        case .topRight:    UnitRect(minX: 0.5, maxX: 1, minY: 0, maxY: 0.5)
        case .bottomLeft:  UnitRect(minX: 0, maxX: 0.5, minY: 0.5, maxY: 1)
        case .bottomRight: UnitRect(minX: 0.5, maxX: 1, minY: 0.5, maxY: 1)
        case .restore, .center, .previousDisplay, .nextDisplay: nil
        }
    }

    static func targetFrame(
        for action: SnapAction,
        in visibleFrame: CGRect,
        gap: CGFloat = 0,
        cycleStep: Int = 0
    ) -> CGRect? {
        unitRect(for: action, cycleStep: cycleStep).map { frame(of: $0, in: visibleFrame, gap: gap) }
    }

    /// 割合で表した領域を、実際の座標に直す。
    ///
    /// 余白(gap)は、画面の端との間に gap、隣のウィンドウとの間にも gap になるように入れる。
    /// 画面の端に接する辺は gap、内側の辺は gap / 2 だけ内側に寄せるので、
    /// 隣り合う 2 枚のウィンドウの間はちょうど gap になる。
    /// 端の座標は整数に丸め、隣り合うウィンドウが重なったりすき間ができたりしないようにする。
    static func frame(of unit: UnitRect, in visibleFrame: CGRect, gap: CGFloat = 0) -> CGRect {
        let bounds = visibleFrame.standardized
        let gap = max(gap, 0)

        func edge(_ fraction: CGFloat, origin: CGFloat, length: CGFloat, inset: CGFloat) -> CGFloat {
            (origin + fraction * length + inset).rounded()
        }
        func inset(at fraction: CGFloat, isStart: Bool) -> CGFloat {
            let isOuter = isStart ? fraction <= 0 : fraction >= 1
            let amount = isOuter ? gap : gap / 2
            return isStart ? amount : -amount
        }

        let left = edge(unit.minX, origin: bounds.minX, length: bounds.width, inset: inset(at: unit.minX, isStart: true))
        let right = edge(unit.maxX, origin: bounds.minX, length: bounds.width, inset: inset(at: unit.maxX, isStart: false))
        let top = edge(unit.minY, origin: bounds.minY, length: bounds.height, inset: inset(at: unit.minY, isStart: true))
        let bottom = edge(unit.maxY, origin: bounds.minY, length: bounds.height, inset: inset(at: unit.maxY, isStart: false))

        return CGRect(x: left, y: top, width: max(right - left, 1), height: max(bottom - top, 1))
    }

    /// 大きさを変えずに、bounds の中央に置く。bounds より大きければ左上をそろえる。
    static func centered(_ size: CGSize, in bounds: CGRect) -> CGRect {
        let bounds = bounds.standardized
        let frame = CGRect(
            x: (bounds.midX - size.width / 2).rounded(),
            y: (bounds.midY - size.height / 2).rounded(),
            width: size.width,
            height: size.height
        )
        return clamp(frame, into: bounds)
    }

    /// 別のディスプレイへ、画面に対する相対的な位置と大きさを保って移す。
    ///
    /// 解像度の違う画面へ移しても、左半分のウィンドウは左半分のままになるように、
    /// 位置と大きさを両方の画面の visibleFrame の比率で拡大・縮小する。
    static func move(_ frame: CGRect, from source: CGRect, to destination: CGRect) -> CGRect {
        let source = source.standardized
        let destination = destination.standardized
        guard source.width > 0, source.height > 0 else { return clamp(frame, into: destination) }

        let scaleX = destination.width / source.width
        let scaleY = destination.height / source.height
        let moved = CGRect(
            x: (destination.minX + (frame.minX - source.minX) * scaleX).rounded(),
            y: (destination.minY + (frame.minY - source.minY) * scaleY).rounded(),
            width: (frame.width * scaleX).rounded(),
            height: (frame.height * scaleY).rounded()
        )
        return clamp(moved, into: destination)
    }

    /// frame に最も近い、最大化・左右半分・1/4 の配置を返す。
    ///
    /// 余白は gaps の値をすべて試す。4 つの辺のずれの最大を「距離」とし、距離が最も小さい配置を選ぶ。
    /// 距離が tolerance を超えるものしかなければ nil。
    static func matchingLayout(
        of frame: CGRect,
        in visibleFrame: CGRect,
        gaps: [CGFloat],
        tolerance: CGFloat
    ) -> SnapLayout? {
        let candidates = SnapAction.allCases.flatMap { action -> [SnapLayout] in
            guard unitRect(for: action) != nil else { return [] }
            let steps = action.cyclesWidth ? Array(widthCycle.indices) : [0]
            return steps.map { SnapLayout(action: action, cycleStep: $0) }
        }
        let frame = frame.standardized
        let bounds = visibleFrame.standardized
        var best: (layout: SnapLayout, distance: CGFloat)?
        for gap in gaps {
            for layout in candidates {
                guard let target = targetFrame(for: layout.action, in: bounds, gap: gap, cycleStep: layout.cycleStep) else { continue }
                let distance = max(
                    abs(target.minX - frame.minX),
                    abs(target.maxX - frame.maxX),
                    abs(target.minY - frame.minY),
                    abs(target.maxY - frame.maxY)
                )
                if distance <= tolerance, distance < (best?.distance ?? .infinity) {
                    best = (layout, distance)
                }
            }
        }
        if let matched = best?.layout { return matched }
        // Dock の表示切り替えなどで visibleFrame より外側まで広がっている場合も、
        // visibleFrame 全体を覆っていれば最大化とみなす。
        if frame.minX <= bounds.minX + tolerance,
           frame.maxX >= bounds.maxX - tolerance,
           frame.minY <= bounds.minY + tolerance,
           frame.maxY >= bounds.maxY - tolerance {
            return SnapLayout(action: .maximize)
        }
        return nil
    }

    /// frame が bounds からはみ出していれば、大きさは変えずに位置だけずらして内側に収める。
    ///
    /// 最小サイズのあるウィンドウが目標より大きくなったときの補正に使う。
    /// bounds より大きい辺は、左端(上端)を bounds にそろえる。
    static func clamp(_ frame: CGRect, into bounds: CGRect) -> CGRect {
        func clampedOrigin(_ origin: CGFloat, length: CGFloat, min lower: CGFloat, max upper: CGFloat) -> CGFloat {
            if length >= upper - lower { return lower }
            return Swift.min(Swift.max(origin, lower), upper - length)
        }
        let frame = frame.standardized
        let bounds = bounds.standardized
        return CGRect(
            x: clampedOrigin(frame.minX, length: frame.width, min: bounds.minX, max: bounds.maxX),
            y: clampedOrigin(frame.minY, length: frame.height, min: bounds.minY, max: bounds.maxY),
            width: frame.width,
            height: frame.height
        )
    }
}
