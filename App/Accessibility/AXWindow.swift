import AppKit
import ApplicationServices

/// AX API で操作するウィンドウ 1 枚。座標はすべて AX 座標。
@MainActor
struct AXWindow {
    let element: AXUIElement
    let application: AXUIElement

    /// 応答しないアプリでメインスレッドが固まらないようにする待ち時間(秒)
    private static let messagingTimeout: Float = 0.5

    /// 前面のアプリでフォーカスされているウィンドウ。取れなければ nil。
    static func focused() -> AXWindow? {
        guard let app = NSWorkspace.shared.frontmostApplication,
              app.processIdentifier != ProcessInfo.processInfo.processIdentifier
        else { return nil }

        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(appElement, messagingTimeout)

        guard let value = appElement.value(of: kAXFocusedWindowAttribute),
              CFGetTypeID(value) == AXUIElementGetTypeID()
        else { return nil }

        // 型 ID を確かめたので強制キャストしてよい
        return AXWindow(element: value as! AXUIElement, application: appElement)
    }

    // MARK: - 状態

    var frame: CGRect? {
        guard let position = element.value(of: kAXPositionAttribute).flatMap(Self.point(from:)),
              let size = element.value(of: kAXSizeAttribute).flatMap(Self.size(from:))
        else { return nil }
        return CGRect(origin: position, size: size)
    }

    var isFullScreen: Bool {
        element.value(of: "AXFullScreen") as? Bool ?? false
    }

    var isMinimized: Bool {
        element.value(of: kAXMinimizedAttribute) as? Bool ?? false
    }

    /// 位置と大きさを変えられるウィンドウか。フルスクリーンや最小化中のものは対象外にする。
    var canBeArranged: Bool {
        !isFullScreen && !isMinimized
            && element.isSettable(kAXPositionAttribute)
            && element.isSettable(kAXSizeAttribute)
    }

    // MARK: - 操作

    /// 目標の frame に合わせる。
    ///
    /// 位置 → 大きさ → 位置の順に設定する。先に位置を決めないと、別の画面へ移すときに
    /// 元の画面の大きさで制限されることがあり、大きさを変えると位置がずれるアプリもあるため、
    /// 最後にもう一度位置を設定する。
    /// 最小サイズなどで目標どおりにならなかったときは、実際の frame を読み直して
    /// bounds の内側に収まるように位置を補正する。
    ///
    /// 戻り値は、設定し終えたあとの実際の frame。
    @discardableResult
    /// bounds が nil なら補正しない(「元に戻す」で、利用者が置いた位置をそのまま再現するとき)。
    func setFrame(_ target: CGRect, keepingInside bounds: CGRect?) -> CGRect? {
        withEnhancedUserInterfaceDisabled {
            setPosition(target.origin)
            setSize(target.size)
            setPosition(target.origin)

            guard let actual = frame else { return nil }
            guard let bounds else { return actual }
            let corrected = LayoutCalculator.clamp(actual, into: bounds)
            guard corrected.origin != actual.origin else { return actual }
            setPosition(corrected.origin)
            return frame
        }
    }

    private func setPosition(_ point: CGPoint) {
        var point = point
        guard let value = AXValueCreate(.cgPoint, &point) else { return }
        element.setValue(value, of: kAXPositionAttribute)
    }

    private func setSize(_ size: CGSize) {
        var size = size
        guard let value = AXValueCreate(.cgSize, &size) else { return }
        element.setValue(value, of: kAXSizeAttribute)
    }

    /// Chrome や Electron 系のアプリは AXEnhancedUserInterface が有効だと
    /// 移動にアニメーションがかかり、位置と大きさが正しく反映されないことがある。
    /// 操作の間だけ無効にして、終わったら元に戻す。
    private func withEnhancedUserInterfaceDisabled<T>(_ body: () -> T) -> T {
        let attribute = "AXEnhancedUserInterface"
        let wasEnabled = application.value(of: attribute) as? Bool ?? false
        if wasEnabled { application.setValue(kCFBooleanFalse, of: attribute) }
        defer {
            if wasEnabled { application.setValue(kCFBooleanTrue, of: attribute) }
        }
        return body()
    }

    // MARK: - AXValue の変換

    private static func point(from value: CFTypeRef) -> CGPoint? {
        guard CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero
        return AXValueGetValue(value as! AXValue, .cgPoint, &point) ? point : nil
    }

    private static func size(from value: CFTypeRef) -> CGSize? {
        guard CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var size = CGSize.zero
        return AXValueGetValue(value as! AXValue, .cgSize, &size) ? size : nil
    }
}

// ウィンドウの切り替え(WindowCatalog)でも使う
extension AXUIElement {
    func value(of attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(self, attribute as CFString, &value) == .success else { return nil }
        return value
    }

    func isSettable(_ attribute: String) -> Bool {
        var settable = DarwinBoolean(false)
        return AXUIElementIsAttributeSettable(self, attribute as CFString, &settable) == .success && settable.boolValue
    }

    @discardableResult
    func setValue(_ value: CFTypeRef, of attribute: String) -> Bool {
        AXUIElementSetAttributeValue(self, attribute as CFString, value) == .success
    }
}
