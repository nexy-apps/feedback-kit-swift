import AppKit

/// フォームのウインドウの大きさを覚えておく。アプリの設定（UserDefaults）に書くので、
/// アプリを終えても Mac を再起動しても残る。場所は覚えない（開くたびにいまの画面の真ん中に出す）
struct WindowSizeStore {
    static let key = "app.nexy.feedback-kit.window-size"
    /// v0.1.3 までの位置と大きさの記録（macOS の setFrameAutosaveName が書いたもの）
    static let legacyKey = "NSWindow Frame FeedbackKitForm"

    let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// 覚えている大きさ（ウインドウの枠の大きさ）。なければ nil
    func load() -> NSSize? {
        if let values = defaults.array(forKey: Self.key) as? [Double],
           values.count == 2, values[0] > 0, values[1] > 0 {
            return NSSize(width: values[0], height: values[1])
        }
        return migrateLegacy()
    }

    func save(_ size: NSSize) {
        guard size.width > 0, size.height > 0 else { return }
        defaults.set([Double(size.width), Double(size.height)], forKey: Self.key)
    }

    /// 前の版の記録（「x y 幅 高さ 画面の x y 幅 高さ」の文字）があれば、大きさだけを引き継いで消す
    private func migrateLegacy() -> NSSize? {
        guard let legacy = defaults.string(forKey: Self.legacyKey) else { return nil }
        defaults.removeObject(forKey: Self.legacyKey)
        let numbers = legacy.split(separator: " ").compactMap { Double($0) }
        guard numbers.count >= 4, numbers[2] > 0, numbers[3] > 0 else { return nil }
        let size = NSSize(width: numbers[2], height: numbers[3])
        save(size)
        return size
    }
}

/// フォームのウインドウを置く場所
enum WindowPlacement {
    /// いまマウスのある画面（見つからなければ主な画面）。メニューバーから開いたとき、作業している画面に出すため
    @MainActor
    static func currentScreen() -> NSScreen? {
        let mouse = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
    }

    /// 画面の使える範囲（メニューバーと Dock を除いたところ）の真ん中に置く枠。
    /// 画面より大きければ、画面に収まるように縮める
    static func centeredFrame(size: NSSize, in visibleFrame: NSRect) -> NSRect {
        let width = min(size.width, visibleFrame.width)
        let height = min(size.height, visibleFrame.height)
        return NSRect(
            x: (visibleFrame.midX - width / 2).rounded(),
            y: (visibleFrame.midY - height / 2).rounded(),
            width: width,
            height: height
        )
    }
}
