extension SnapAction {
    /// メニューと設定画面に表示する名前
    var title: String {
        switch self {
        case .leftHalf: "左半分"
        case .rightHalf: "右半分"
        case .maximize: "最大化"
        case .restore: "元に戻す"
        case .topLeft: "左上 1/4"
        case .topRight: "右上 1/4"
        case .bottomLeft: "左下 1/4"
        case .bottomRight: "右下 1/4"
        case .center: "中央に配置"
        case .previousDisplay: "左のディスプレイへ"
        case .nextDisplay: "右のディスプレイへ"
        }
    }

    /// メニューと設定画面で区切り線を入れるまとまり
    static let groups: [[SnapAction]] = [
        [.leftHalf, .rightHalf, .maximize, .restore],
        [.topLeft, .topRight, .bottomLeft, .bottomRight],
        [.center],
        [.previousDisplay, .nextDisplay],
    ]
}
