import Foundation

/// 画面に出す決まった文。仕様のノートの 12 の節で決まっている文もここにまとめる
/// （仕様の文が変わったときに、直すところを 1 か所にするため）。
/// どれも、いまの画面の言語（アプリの言語）で引く。英語の訳は Resources/Localizable.xcstrings にある
enum FormText {
    // MARK: ウインドウ

    static func windowTitle(appName: String) -> String {
        localized("不具合の報告・改善の依頼 — \(appName)")
    }

    // MARK: 項目

    /// 上のタブ（読み上げに使う名前）
    static var kindPicker: String { localized("種類") }

    static var titlePlaceholder: String { localized("例：ウインドウが閉じない") }
    /// 題名の見出しの横の説明（題名はいつも必須なので、1 つの文として訳す）
    static var titleNote: String { localized("必須・短く") }
    static var required: String { localized("必須") }
    static var optional: String { localized("任意") }

    // MARK: 画像

    static var imageTitle: String { localized("画像") }
    static var imageNote: String { localized("任意・\(FeedbackLimits.imageCountMax) 枚まで・公開されません") }
    static var imageDropHint: String { localized("ここにドラッグするか、⌘V で貼り付け") }
    static var chooseFile: String { localized("ファイルを選ぶ…") }
    static var removeImage: String { localized("この画像を外す") }
    static var unreadableImage: String { localized("画像として読めないファイルがありました。") }
    static var tooManyImages: String { localized("画像は \(FeedbackLimits.imageCountMax) 枚まで添付できます。") }

    // MARK: 一緒に送る情報（12 の節）

    static func contextTitle(count: Int) -> String {
        localized("一緒に送る情報（\(count) 件）")
    }

    static var contextDescription: String { localized("版・macOS・Mac の種類・アプリの設定など。個人の情報は含みません") }
    static var contextExpanded: String { localized("開いています") }
    static var contextCollapsed: String { localized("閉じています") }
    static var contextHint: String { localized("押すと、一緒に送る情報の一覧を開け閉めします") }

    // MARK: 送る

    /// フォームの下に書いておく文（12 の節）
    static var publicNotice: String { localized("送った内容は GitHub で公開されます。画像は公開されません（作者だけが見ます）") }
    static var send: String { localized("送る") }
    static var sendHelp: String { localized("⌘↩ でも送れます") }
    static var sending: String { localized("送っています…") }
    static var fixProblems: String { localized("赤い字の項目を直してから送ってください。") }

    // MARK: 受け付けました（8・12 の節）

    static var accepted: String { localized("受け付けました") }
    static var issueNotice: String { localized("返事や経過は、Issue のページに書きます") }
    static var viewProgress: String { localized("経過を見る") }
    static var writeAnother: String { localized("続けて書く") }
    static var close: String { localized("閉じる") }
}
