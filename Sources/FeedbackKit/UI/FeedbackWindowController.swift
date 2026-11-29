import AppKit
import SwiftUI

/// フォームのウインドウを 1 つだけ持つ
@MainActor
final class FeedbackWindowController: NSObject, NSWindowDelegate {
    static let shared = FeedbackWindowController()

    private var window: NSWindow?
    private var model: FeedbackFormModel?
    private var keyMonitor: Any?
    private var mouseMonitor: Any?
    private let sizeStore = WindowSizeStore()
    /// 初めて開くときの大きさ（ウインドウの枠の大きさ）
    private var defaultFrameSize = NSSize(width: 560, height: 760)
    /// 部品が自分でウインドウを置いている間は true（そのときの大きさは覚えない）
    private var isPlacing = false

    func show(_ configuration: FeedbackConfiguration) {
        if let window, let model {
            // 開いていれば、渡されたもの（設定の値など）を新しくして前に出す。
            // 閉じたあとも書きかけは残しておく（アプリを終えるまで）
            model.configuration = configuration
            window.title = Self.title(for: configuration)
            // 閉じていたなら、いまの画面の真ん中に出し直す。開いているときは動かさない（書いている途中で動くと困るため）
            if !window.isVisible { place(window) }
            bringToFront(window)
            return
        }

        let model = FeedbackFormModel(configuration: configuration)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 760),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = Self.title(for: configuration)
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.contentViewController = NSHostingController(
            rootView: FeedbackFormView(model: model) { [weak window] in
                window?.performClose(nil)
            }
        )
        window.setContentSize(NSSize(width: 560, height: 760))
        defaultFrameSize = window.frame.size

        self.window = window
        self.model = model
        installKeyMonitor()
        installMouseMonitor()
        place(window)
        bringToFront(window)
    }

    /// 覚えている大きさ（なければ初めの大きさ）で、いまマウスのある画面の真ん中に置く
    private func place(_ window: NSWindow) {
        guard let screen = WindowPlacement.currentScreen() else { return }
        let size = sizeStore.load() ?? defaultFrameSize
        isPlacing = true
        window.setFrame(WindowPlacement.centeredFrame(size: size, in: screen.visibleFrame), display: false)
        isPlacing = false
    }

    func windowDidResize(_ notification: Notification) {
        // 利用者が大きさを変えたとき（縁をつかむ・ズーム）だけ覚える。
        // 部品が画面に収まるように縮めて置いたときの大きさは覚えない
        guard !isPlacing, let window else { return }
        sizeStore.save(window.frame.size)
    }

    static func title(for configuration: FeedbackConfiguration) -> String {
        FormText.windowTitle(appName: configuration.appName)
    }

    private func bringToFront(_ window: NSWindow) {
        // メニューバーだけのアプリでも前に出るよう、アプリごと前に出す
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        // 変換中の文字があれば確定させてから閉じる（書きかけに残るように）
        if let window { CompositionCommitter.commitMarkedText(in: window) }
        model?.windowDidClose()
    }

    func windowDidResignKey(_ notification: Notification) {
        // ほかのウインドウやアプリに移ったら、変換中の文字を確定させる（カーソルは欄に残す）
        if let window { CompositionCommitter.commitMarkedText(in: window) }
    }

    /// フォームのウインドウに届くキーやクリックを、届く前に見る。
    /// handler が true を返したら、そのイベントは受けたものとして、ほかへは渡さない
    private func addMonitor(
        matching mask: NSEvent.EventTypeMask,
        handler: @escaping @MainActor (NSEvent, NSWindow) -> Bool
    ) -> Any? {
        NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            // イベントの知らせは画面の動きと同じところ（main）で届く
            nonisolated(unsafe) let event = event
            let handled = MainActor.assumeIsolated { () -> Bool in
                guard let window = self?.window, event.window === window else { return false }
                return handler(event, window)
            }
            return handled ? nil : event
        }
    }

    /// 書いている欄の外をクリックしたら、欄からフォーカスを外す
    /// （空いているところ・選択肢・画像の欄などをクリックしても、変換中の文字が確定するように）。
    /// クリックそのものは、いつもどおり届ける
    private func installMouseMonitor() {
        guard mouseMonitor == nil else { return }
        mouseMonitor = addMonitor(matching: [.leftMouseDown, .rightMouseDown]) { event, window in
            CompositionCommitter.endEditingIfOutside(clickAt: event.locationInWindow, in: window)
            return false
        }
    }

    /// ⌘V は画像があれば添付し、ないときは文字の貼り付けにする。
    /// アプリに編集のメニューがなくても、⌘X・⌘C・⌘V・⌘A・⌘Z・⌘W が効くようにする
    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = addMonitor(matching: .keyDown) { [weak self] event, window in
            self?.handleKey(event, in: window) ?? false
        }
    }

    /// 編集のキー（⌘ と組み合わせる文字）と、送る動き
    private static let editActions: [String: Selector] = [
        "x": #selector(NSText.cut(_:)),
        "c": #selector(NSText.copy(_:)),
        "v": #selector(NSText.paste(_:)),
        "a": #selector(NSText.selectAll(_:)),
        "z": Selector(("undo:")),
    ]

    /// 受けたら true（ほかへは渡さない）
    private func handleKey(_ event: NSEvent, in window: NSWindow) -> Bool {
        // Caps Lock などは見ず、⌘・⇧・⌥・⌃ だけで比べる
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        guard let key = event.charactersIgnoringModifiers?.lowercased() else { return false }

        switch (flags, key) {
        case ([.command, .shift], "z"):
            return NSApp.sendAction(Selector(("redo:")), to: nil, from: window)
        case (.command, "w"):
            window.performClose(nil)
            return true
        case (.command, "v"):
            // 画像があれば添付し、なければ文字の貼り付けにする
            if let model, model.accepted == nil, model.pasteImages(from: .general) { return true }
            fallthrough
        case (.command, _):
            guard let action = Self.editActions[key] else { return false }
            return NSApp.sendAction(action, to: nil, from: window)
        default:
            return false
        }
    }
}
