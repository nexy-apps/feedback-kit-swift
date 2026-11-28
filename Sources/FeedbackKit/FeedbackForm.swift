import AppKit
import SwiftUI

/// 自動で付ける情報に入れる、アプリごとの大事な設定の 1 行。
/// 名前は設定の画面と同じ言葉で「タブの名前：項目の名前」と書き、値も画面に出ているもの（オン／オフなど）にする
public struct FeedbackSetting: Equatable, Sendable {
    public var name: String
    public var value: String

    public init(name: String, value: String) {
        self.name = name
        self.value = value
    }
}

/// 「不具合の報告・改善の依頼」のフォーム。アプリから呼ぶ入口
@MainActor
public enum FeedbackForm {
    /// フォームのウインドウを開く（すでに開いていれば前に出す）。
    ///
    /// 版・ビルド番号・macOS の版・Mac の種類は部品が自分で集める。
    ///
    /// - Parameters:
    ///   - appID: アプリの ID。Bundle ID と同じ文字（例 `app.nexy.Pinshelf`。大文字と小文字も区別する）。
    ///     開発用の版でも本番の ID を渡す
    ///   - appName: 画面に出すアプリの名前（例 `Pinshelf`）
    ///   - endpoint: 中継の URL（例 `https://feedback.example.workers.dev`）。部品が `/api/reports` を足して送る
    ///   - settings: 不具合の報告に付ける、アプリごとの大事な設定。呼ぶたびにいまの値を渡す
    public static func show(
        appID: String,
        appName: String,
        endpoint: URL,
        settings: [FeedbackSetting] = []
    ) {
        let configuration = FeedbackConfiguration(
            appID: appID,
            appName: appName,
            endpoint: endpoint,
            settings: settings
        )
        FeedbackWindowController.shared.show(configuration)
    }
}

/// フォームのウインドウを 1 つだけ持つ
@MainActor
final class FeedbackWindowController: NSObject, NSWindowDelegate {
    static let shared = FeedbackWindowController()

    private var window: NSWindow?
    private var model: FeedbackFormModel?
    private var keyMonitor: Any?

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
        // 受け付けたあとに閉じたら、次は新しいフォームから始める
        if model?.accepted != nil { model?.startOver() }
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

    private func handleKey(_ event: NSEvent, in window: NSWindow) -> Bool {
        // Caps Lock などは見ず、⌘・⇧・⌥・⌃ だけで比べる
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        guard flags == .command || flags == [.command, .shift],
              let key = event.charactersIgnoringModifiers?.lowercased()
        else { return false }

        if flags == [.command, .shift] {
            return key == "z" && NSApp.sendAction(Selector(("redo:")), to: nil, from: window)
        }
        switch key {
        case "v":
            if let model, model.accepted == nil, model.pasteImages(from: .general) { return true }
            return NSApp.sendAction(#selector(NSText.paste(_:)), to: nil, from: window)
        case "c":
            return NSApp.sendAction(#selector(NSText.copy(_:)), to: nil, from: window)
        case "x":
            return NSApp.sendAction(#selector(NSText.cut(_:)), to: nil, from: window)
        case "a":
            return NSApp.sendAction(#selector(NSText.selectAll(_:)), to: nil, from: window)
        case "z":
            return NSApp.sendAction(Selector(("undo:")), to: nil, from: window)
        case "w":
            window.performClose(nil)
            return true
        default:
            return false
        }
    }
}
