import CoreGraphics

/// 1 枚のディスプレイ。座標はすべて AX 座標(メイン画面の左上が原点)。
struct DisplayArea: Equatable {
    /// 画面全体
    var frame: CGRect
    /// メニューバーと Dock を除いた、ウィンドウを置ける領域
    var visibleFrame: CGRect
}

/// ウィンドウがどのディスプレイにあるかを決める。
enum ScreenResolver {
    /// ウィンドウの「今の画面」の番号を返す。
    ///
    /// 1. ウィンドウの中心点がある画面
    /// 2. 中心点がどの画面にもない(画面の段差のすき間など)ときは、重なる面積が最も大きい画面
    /// 3. どの画面とも重ならないときは、中心点に最も近い画面
    ///
    /// 画面がひとつもなければ nil。
    static func displayIndex(for windowFrame: CGRect, in displays: [DisplayArea]) -> Int? {
        guard !displays.isEmpty else { return nil }
        let center = CGPoint(x: windowFrame.midX, y: windowFrame.midY)

        if let index = displays.firstIndex(where: { $0.frame.contains(center) }) {
            return index
        }

        let overlaps = displays.map { area(of: $0.frame.intersection(windowFrame)) }
        if let best = overlaps.indices.max(by: { overlaps[$0] < overlaps[$1] }), overlaps[best] > 0 {
            return best
        }

        return displays.indices.min {
            distance(from: center, to: displays[$0].frame) < distance(from: center, to: displays[$1].frame)
        }
    }

    enum Direction {
        case next
        case previous
    }

    /// 隣のディスプレイの番号。
    ///
    /// ディスプレイを左から右へ(x が同じなら上から下へ)並べた順で、次または前の画面を返す。
    /// 端まで行ったら反対の端に戻る。ディスプレイが 1 枚しかなければ nil。
    static func adjacentDisplayIndex(from index: Int, in displays: [DisplayArea], direction: Direction) -> Int? {
        guard displays.count > 1, displays.indices.contains(index) else { return nil }
        let order = displays.indices.sorted { a, b in
            let fa = displays[a].frame
            let fb = displays[b].frame
            return fa.minX != fb.minX ? fa.minX < fb.minX : fa.minY < fb.minY
        }
        guard let position = order.firstIndex(of: index) else { return nil }
        let offset = direction == .next ? 1 : order.count - 1
        return order[(position + offset) % order.count]
    }

    private static func area(of rect: CGRect) -> CGFloat {
        rect.isNull ? 0 : rect.width * rect.height
    }

    private static func distance(from point: CGPoint, to rect: CGRect) -> CGFloat {
        let dx = max(rect.minX - point.x, 0, point.x - rect.maxX)
        let dy = max(rect.minY - point.y, 0, point.y - rect.maxY)
        return (dx * dx + dy * dy).squareRoot()
    }
}
