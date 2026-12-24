import ApplicationServices
import CoreGraphics
import Darwin

/// AX のウィンドウの、CGWindowList でのウィンドウ番号を読む。
///
/// 番号を読む公開 API はないので、HIServices の非公開の関数 `_AXUIElementGetWindow` を使う。
/// 位置・大きさ・タイトルだけでは、同じ位置に重なったウィンドウを見分けられないため。
/// macOS の更新で関数がなくなっても起動できるように、リンクせずに実行時に探す。見つからなければ nil を返し、
/// 呼び出し側は位置・大きさ・タイトルでの照らし合わせに戻る。
@MainActor
enum AXWindowNumber {
    private typealias GetWindow = @convention(c) (AXUIElement, UnsafeMutablePointer<CGWindowID>) -> AXError

    private static let getWindow: GetWindow? = {
        // RTLD_DEFAULT。C のマクロなので Swift には取り込まれない
        let everyLoadedImage = UnsafeMutableRawPointer(bitPattern: -2)
        guard let symbol = dlsym(everyLoadedImage, "_AXUIElementGetWindow") else { return nil }
        return unsafeBitCast(symbol, to: GetWindow.self)
    }()

    static func read(from window: AXUIElement) -> CGWindowID? {
        guard let getWindow else { return nil }
        var number: CGWindowID = 0
        guard getWindow(window, &number) == .success, number != 0 else { return nil }
        return number
    }
}
