import CoreGraphics

/// Cocoa 座標(NSScreen・NSWindow)と AX 座標(Accessibility API)の変換。
///
/// - Cocoa: 原点はメイン画面の左下。y は上に向かって増える。
/// - AX:    原点はメイン画面の左上。y は下に向かって増える。
///
/// 「メイン画面」はメニューバーのある画面(`NSScreen.screens[0]`)。
/// どちらの座標系も原点はこの画面の角にあり、x 軸は共通なので、
/// 変換に必要なのはメイン画面の高さだけになる。ほかの画面が上下左右の
/// どこに並んでいても、解像度が違っても、同じ式で変換できる。
///
/// 座標系の変換はこのファイルの外では書かない。
enum CoordinateConverter {
    static func axRect(fromCocoa rect: CGRect, primaryScreenHeight: CGFloat) -> CGRect {
        flip(rect, primaryScreenHeight: primaryScreenHeight)
    }

    static func cocoaRect(fromAX rect: CGRect, primaryScreenHeight: CGFloat) -> CGRect {
        flip(rect, primaryScreenHeight: primaryScreenHeight)
    }

    /// y 軸の反転は自分自身の逆変換なので、両方向で同じ式を使う。
    private static func flip(_ rect: CGRect, primaryScreenHeight: CGFloat) -> CGRect {
        let rect = rect.standardized
        return CGRect(
            x: rect.minX,
            y: primaryScreenHeight - rect.maxY,
            width: rect.width,
            height: rect.height
        )
    }
}
