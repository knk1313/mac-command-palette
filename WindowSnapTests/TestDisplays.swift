import CoreGraphics

/// テストで使うディスプレイの配置。値は NSScreen が返す Cocoa 座標(左下が原点)。
enum TestDisplays {
    /// メイン画面 1440×900。上にメニューバー 25pt、下に Dock 70pt。
    static let primaryFrame = CGRect(x: 0, y: 0, width: 1440, height: 900)
    static let primaryVisible = CGRect(x: 0, y: 70, width: 1440, height: 805)
    static let primaryHeight: CGFloat = 900

    /// 右に並べた 1920×1080。下端をメイン画面にそろえる。
    static let rightFrame = CGRect(x: 1440, y: 0, width: 1920, height: 1080)
    static let rightVisible = CGRect(x: 1440, y: 0, width: 1920, height: 1055)

    /// 上に置いた 1920×1080。左に 240pt はみ出す。
    static let aboveFrame = CGRect(x: -240, y: 900, width: 1920, height: 1080)
    static let aboveVisible = CGRect(x: -240, y: 900, width: 1920, height: 1055)

    /// 下に置いた 1920×1080。
    static let belowFrame = CGRect(x: 0, y: -1080, width: 1920, height: 1080)

    /// 左に置いた 2560×1440 の大きい画面。縦方向に 300pt 下へずらす。
    static let leftFrame = CGRect(x: -2560, y: -300, width: 2560, height: 1440)
}
