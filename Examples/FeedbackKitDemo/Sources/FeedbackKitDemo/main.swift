import AppKit
import FeedbackKit

// 見本のアプリ。起動するとフォームを開く。メニューの「不具合の報告・改善の依頼…」からも開ける。
// 送り先は FEEDBACK_KIT_ENDPOINT（ないときは手元の中継 http://localhost:8787）。
// フォームの言語はアプリの言語に合わせる。-AppleLanguages "(en)" を付けて開くと英語になる

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // フォームの言語は、この言語に合わせて決まる（起動したときの確かめ用）
        FileHandle.standardError.write(Data("アプリの言語：\(Bundle.main.preferredLocalizations)\n".utf8))
        let mainMenu = NSMenu()
        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "不具合の報告・改善の依頼…", action: #selector(openFeedback), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "終了", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        mainMenu.addItem(appItem)
        NSApp.mainMenu = mainMenu
        openFeedback()
    }

    @objc func openFeedback() {
        let endpoint = ProcessInfo.processInfo.environment["FEEDBACK_KIT_ENDPOINT"] ?? "http://localhost:8787"
        FeedbackForm.show(
            appID: "app.nexy.Pinshelf",
            appName: "見本",
            endpoint: URL(string: endpoint)!,
            settings: [
                FeedbackSetting(name: "出し方：ドラッグを始めたら、画面の端に棚を出す", value: "オン"),
                FeedbackSetting(name: "出し方：ドラッグ中にマウスを振ったら、棚を出す", value: "オフ"),
            ]
        )
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
