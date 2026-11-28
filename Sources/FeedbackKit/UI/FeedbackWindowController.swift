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

    func show(_ configuration: FeedbackConfiguration) {
        if let window, let model {
            // 開いていれば、渡されたもの（設定の値など）を新しくして前に出す。
            // 閉じたあとも書きかけは残しておく（アプリを終えるまで）
            model.configuration = configuration
            window.title = Self.title(for: configuration)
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
        window.center()
        window.setFrameAutosaveName("FeedbackKitForm")

        self.window = window
        self.model = model
        installKeyMonitor()
        installMouseMonitor()
        bringToFront(window)
    }

    static func title(for configuration: FeedbackConfiguration) -> String {
        "不具合の報告・改善の依頼 — \(configuration.appName)"
    }

    private func bringToFront(_ window: NSWindow) {
        // メニューバーだけのアプリでも前に出るよう、アプリごと前に出す
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        // 変換中の文字があれば確定させてから閉じる（書きかけに残るように）
        if let window { CompositionCommitter.commitMarkedText(in: window) }
        // 受け付けたあとに閉じたら、次は新しいフォームから始める
        if model?.accepted != nil { model?.startOver() }
    }

    func windowDidResignKey(_ notification: Notification) {
        // ほかのウインドウやアプリに移ったら、変換中の文字を確定させる（カーソルは欄に残す）
        if let window { CompositionCommitter.commitMarkedText(in: window) }
    }

    /// フォームのウインドウの中のクリックを見る。書いている欄の外をクリックしたら、欄からフォーカスを外す
    /// （空いているところ・選択肢・画像の欄などをクリックしても、変換中の文字が確定するように）
    private func installMouseMonitor() {
        guard mouseMonitor == nil else { return }
        mouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            nonisolated(unsafe) let event = event
            MainActor.assumeIsolated {
                guard let window = self?.window, event.window === window else { return }
                CompositionCommitter.endEditingIfOutside(clickAt: event.locationInWindow, in: window)
            }
            // クリックそのものは、いつもどおり届ける
            return event
        }
    }

    /// フォームのウインドウでのキー操作を受ける。
    /// ⌘V は画像があれば添付し、ないときは文字の貼り付けにする。
    /// アプリに編集のメニューがなくても、⌘X・⌘C・⌘V・⌘A・⌘Z・⌘W が効くようにする
    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            // キーの知らせは画面の動きと同じところ（main）で届く
            nonisolated(unsafe) let event = event
            let handled = MainActor.assumeIsolated { () -> Bool in
                guard let self, let window = self.window, event.window === window else { return false }
                return self.handleKey(event, in: window)
            }
            return handled ? nil : event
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
