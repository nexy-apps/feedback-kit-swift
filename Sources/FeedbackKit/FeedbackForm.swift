import Foundation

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
    ///   - settings: 報告に付ける、アプリごとの大事な設定（不具合・改善の依頼のどちらにも付ける）。呼ぶたびにいまの値を渡す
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
