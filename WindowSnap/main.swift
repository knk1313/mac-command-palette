import AppKit

// Dock に出さないメニューバー常駐アプリ(Info.plist の LSUIElement = YES はビルド設定で生成)
let delegate = AppDelegate()
NSApplication.shared.delegate = delegate
NSApplication.shared.run()
