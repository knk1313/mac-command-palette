import CoreGraphics
import Foundation

/// ウィンドウの一覧(CGWindowListCopyWindowInfo)から読んだウィンドウ 1 枚。
///
/// frame は CGWindowList の座標で、原点はメイン画面の左上。AX 座標と同じ座標系なので、
/// AX から読んだ frame とそのまま比べられる(変換は要らない)。
struct SwitcherWindowInfo: Equatable, Sendable {
    var windowID: UInt32
    var pid: Int32
    /// ウィンドウのタイトル。画面収録の許可がないと CGWindowList では空になるので、AX から補う
    var title: String
    var frame: CGRect
    var layer: Int
    var alpha: Double
    /// 今のデスクトップに見えているか。ほかのデスクトップ・フルスクリーンの別の画面・最小化中は false
    var isOnScreen: Bool
}

/// ウィンドウの切り替え(⌥⇥)の、画面や AX に触らない計算。
enum WindowSwitcherLogic {
    /// これより小さいウィンドウは、ツールチップや補助のウィンドウとみなして並べない
    static let minimumSize = CGSize(width: 100, height: 60)

    /// 通常のウィンドウか。通常のウィンドウの層(layer 0)にあり、透明でなく、小さすぎないもの。
    /// AX で照らし合わせる前の絞り込みにも使う
    static func isNormalWindow(_ window: SwitcherWindowInfo) -> Bool {
        window.layer == 0
            && window.alpha > 0
            && window.frame.width >= minimumSize.width
            && window.frame.height >= minimumSize.height
    }

    /// 切り替えの候補を選んで並べる。
    ///
    /// - 通常のウィンドウの層(layer 0)にあり、透明でなく、小さすぎないもの
    /// - 通常のアプリ(Dock に出るアプリ)のもので、このアプリ自身のものではないもの
    /// - 今のデスクトップに見えていないウィンドウは、タイトルのあるものだけ。
    ///   見えないウィンドウにはタイトルのない補助のウィンドウが多く、それを除くため
    ///
    /// 並び順は、recency(使った順の記録)にあるものを最近使った順に並べ、記録にないものを後ろに続ける。
    /// 記録にないものは、見えているウィンドウを手前から順に、そのあとに見えていないウィンドウを続ける。
    /// windows は CGWindowList の順(手前から奥)のまま渡す。
    ///
    /// 前面のアプリ(frontmostPID)のいちばん手前のウィンドウは、先頭に移す。
    /// 前面のアプリとウィンドウの重なり順が食い違うことがあり、そのままだと 2 番目(開いたときに選ぶ候補)が
    /// 今使っているウィンドウになって、切り替えても何も変わらなくなるため。
    static func candidates(
        from windows: [SwitcherWindowInfo],
        regularApps: Set<Int32>,
        excluding ownPID: Int32,
        frontmostPID: Int32? = nil,
        recency: WindowRecency = WindowRecency()
    ) -> [SwitcherWindowInfo] {
        var seen = Set<UInt32>()
        let usable = windows.filter { window in
            guard isNormalWindow(window),
                  regularApps.contains(window.pid),
                  window.pid != ownPID,
                  window.isOnScreen || !window.title.trimmingCharacters(in: .whitespaces).isEmpty
            else { return false }
            return seen.insert(window.windowID).inserted
        }
        var ordered = recency.sorted(usable.filter(\.isOnScreen) + usable.filter { !$0.isOnScreen }, id: \.windowID)
        if let frontmostPID,
           let front = usable.first(where: { $0.pid == frontmostPID && $0.isOnScreen }),
           let index = ordered.firstIndex(of: front), index > 0 {
            ordered.insert(ordered.remove(at: index), at: 0)
        }
        return ordered
    }

    /// 開いたときに選ぶ番号。手前のウィンドウは今使っているものなので、2 番目(1 つ前に使ったもの)を選ぶ
    static func initialSelection(count: Int) -> Int {
        count > 1 ? 1 : 0
    }

    /// 選ぶ番号を 1 つ進める(backward なら戻す)。端まで行ったら反対の端に戻る
    static func step(from index: Int, count: Int, backward: Bool) -> Int {
        guard count > 0 else { return 0 }
        let offset = backward ? count - 1 : 1
        return (min(max(index, 0), count - 1) + offset) % count
    }

    /// 矢印キーでの移動。上下は列の数だけ動き、はみ出すなら動かない
    static func move(from index: Int, count: Int, columns: Int, rows offset: Int) -> Int {
        guard count > 0, columns > 0 else { return 0 }
        let next = index + offset * columns
        return (0..<count).contains(next) ? next : index
    }

    /// AX のウィンドウの中から、CGWindowList のウィンドウに当たるものを探す。
    ///
    /// ウィンドウ番号が同じものを選ぶ。番号を読めないとき(AXWindowNumber を参照)と、同じ番号がないときは、
    /// 位置と大きさ、タイトルで照らし合わせる。
    /// 1. 位置と大きさが同じで、タイトルも同じもの
    /// 2. 番号を読めず、位置と大きさが同じで、タイトルの後ろに「 - 」で語を足したものが 1 つだけ。
    ///    Chrome は、AX のタイトルにだけアプリ名などを足す
    /// 3. 位置と大きさが同じものが 1 つだけ
    /// 4. タイトルが同じものが 1 つだけ(最小化中などで位置が読めないとき)
    /// どれにも当たらなければ nil。
    ///
    /// 番号を読めないウィンドウが交じるときは、その中だけから探す。番号を読めたほかのウィンドウは、
    /// 選んだものと違うとわかっているため。
    ///
    /// すべての番号を読めて、同じ番号がないときも位置で探すのは、macOS 標準のタブのため。後ろのタブは CGWindowList には 1 枚の
    /// ウィンドウとして出るが、AX には前のタブしか出ない。同じ位置にある、そのタブのまとまりを選ぶ
    static func matchIndex(
        windowID: UInt32,
        title: String,
        frame: CGRect,
        in candidates: [(windowID: UInt32?, title: String, frame: CGRect?)]
    ) -> Int? {
        if let index = candidates.firstIndex(where: { $0.windowID == windowID }) {
            return index
        }
        let unnumbered = candidates.indices.filter { candidates[$0].windowID == nil }
        let searched = unnumbered.isEmpty ? Array(candidates.indices) : unnumbered
        let sameFrame = searched.filter { index in
            guard let other = candidates[index].frame else { return false }
            return isSameFrame(other, frame)
        }
        if !title.isEmpty, let index = sameFrame.first(where: { candidates[$0].title == title }) {
            return index
        }
        if !title.isEmpty {
            let extended = sameFrame.filter {
                candidates[$0].windowID == nil && candidates[$0].title.hasPrefix(title + " - ")
            }
            if extended.count == 1 { return extended[0] }
        }
        if sameFrame.count == 1 {
            return sameFrame[0]
        }
        guard !title.isEmpty else { return nil }
        let sameTitle = searched.filter { candidates[$0].title == title }
        return sameTitle.count == 1 ? sameTitle[0] : nil
    }

    /// 前面に出したあと、同じアプリの別のウィンドウが手前に残っているか(上げ直すか)。
    ///
    /// 利用者がほかのアプリへ移ったあとや、選んだウィンドウが今のデスクトップに見えていないときは、上げ直さない。
    /// onScreenWindows は、見えている通常のウィンドウを手前から奥の順に渡す
    static func needsRaisingAgain(
        windowID: UInt32,
        pid: Int32,
        frontmostPID: Int32?,
        onScreenWindows: [SwitcherWindowInfo]
    ) -> Bool {
        guard frontmostPID == pid, onScreenWindows.contains(where: { $0.windowID == windowID }) else { return false }
        return onScreenWindows.first(where: { $0.pid == pid })?.windowID != windowID
    }

    /// アプリによっては 1pt 未満の端数が出るので、少しのずれは同じとみなす
    private static func isSameFrame(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) <= 2 && abs(a.minY - b.minY) <= 2
            && abs(a.width - b.width) <= 2 && abs(a.height - b.height) <= 2
    }

    /// 一覧の列の数。maxWidth に収まる範囲で、候補の数を超えない
    static func columns(count: Int, itemWidth: CGFloat, spacing: CGFloat, maxWidth: CGFloat) -> Int {
        guard count > 0, itemWidth > 0 else { return 1 }
        let fitting = Int(((maxWidth + spacing) / (itemWidth + spacing)).rounded(.down))
        return max(1, min(count, fitting))
    }

    /// 一覧のパネルの位置と大きさ。
    ///
    /// area(画面のメニューバーと Dock を除いた領域)の中央に置き、はみ出すなら大きさを縮めて収める。
    /// 座標系は area と同じものを返す(呼び出し側は NSScreen の Cocoa 座標を渡す)。
    static func panelFrame(contentSize: CGSize, in area: CGRect) -> CGRect {
        // 端数を切り捨てて、丸めで area からはみ出さないようにする
        let width = min(contentSize.width, area.width).rounded(.down)
        let height = min(contentSize.height, area.height).rounded(.down)
        return CGRect(
            x: (area.midX - width / 2).rounded(.down),
            y: (area.midY - height / 2).rounded(.down),
            width: width,
            height: height
        )
    }
}
