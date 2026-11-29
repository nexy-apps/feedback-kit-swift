import Foundation

/// 画面に出す決まった文。仕様のノートの 12 の節で決まっている文もここにまとめる
/// （仕様の文が変わったときに、直すところを 1 か所にするため）
enum FormText {
    // MARK: ウインドウ

    static func windowTitle(appName: String) -> String {
        "不具合の報告・改善の依頼 — \(appName)"
    }

    // MARK: 項目

    /// 上のタブ（読み上げに使う名前）
    static let kindPicker = "種類"

    static let titlePlaceholder = "例：ウインドウが閉じない"
    static let titleNote = "短く"
    static let required = "必須"
    static let optional = "任意"

    // MARK: 画像

    static let imageTitle = "画像"
    static let imageNote = "任意・\(FeedbackLimits.imageCountMax) 枚まで・公開されません"
    static let imageDropHint = "ここにドラッグするか、⌘V で貼り付け"
    static let chooseFile = "ファイルを選ぶ…"
    static let removeImage = "この画像を外す"
    static let unreadableImage = "画像として読めないファイルがありました。"
    static let tooManyImages = "画像は \(FeedbackLimits.imageCountMax) 枚まで添付できます。"

    // MARK: 一緒に送る情報（12 の節）

    static func contextTitle(count: Int) -> String {
        "一緒に送る情報（\(count) 件）"
    }

    static let contextDescription = "版・macOS・Mac の種類・アプリの設定など。個人の情報は含みません"
    static let contextExpanded = "開いています"
    static let contextCollapsed = "閉じています"
    static let contextHint = "押すと、一緒に送る情報の一覧を開け閉めします"

    // MARK: 送る

    /// フォームの下に書いておく文（12 の節）
    static let publicNotice = "送った内容は GitHub で公開されます。画像は公開されません（作者だけが見ます）"
    static let send = "送る"
    static let sendHelp = "⌘↩ でも送れます"
    static let sending = "送っています…"
    static let fixProblems = "赤い字の項目を直してから送ってください。"

    // MARK: 受け付けました（8・12 の節）

    static let accepted = "受け付けました"
    static let issueNotice = "返事や経過は、Issue のページに書きます"
    static let viewProgress = "経過を見る"
    static let writeAnother = "続けて書く"
    static let close = "閉じる"
}
