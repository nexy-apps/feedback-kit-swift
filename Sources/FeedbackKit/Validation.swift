import Foundation

/// 文字数の上限など（仕様の 3 の節）
enum FeedbackLimits {
    static let titleMax = 100
    static let textMax = 5_000
    static let contextCountMax = 20
    static let contextNameMax = 60
    static let contextValueMax = 200
    static let imageCountMax = 3
    /// 画像 1 枚の上限（1 MiB）
    static let imageBytesMax = 1_048_576
    /// 画像の長い辺
    static let imagePixelMax = 2_000

    /// 文字数の数え方。Unicode のコードポイントの数で数える
    /// （中継と数え方をそろえるため 1 か所にまとめる。仕様のノートの 15 の節で確かめ中）
    static func count(_ text: String) -> Int {
        text.unicodeScalars.count
    }

    /// 上限の文字数で切る
    static func prefix(_ text: String, _ max: Int) -> String {
        guard count(text) > max else { return text }
        var scalars = String.UnicodeScalarView()
        scalars.append(contentsOf: text.unicodeScalars.prefix(max))
        return String(scalars)
    }
}

/// 項目の問題
enum FieldProblem: Equatable, Sendable {
    /// 書いていない（要る項目）
    case missing
    /// 長すぎる
    case tooLong(limit: Int)

    /// 画面に出す文
    var message: String {
        switch self {
        case .missing: "書いてください"
        case .tooLong(let limit): "\(limit.formatted()) 文字までにしてください"
        }
    }
}

/// 書きかけを確かめ、送る中身を組み立てる
enum ReportBuilder {
    /// 確かめる・送る項目（題名と、いまの種類のタブの項目）
    static func activeFields(of draft: FeedbackDraft) -> [FeedbackField] {
        [.title] + draft.kind.fields
    }

    /// いまの種類の項目を確かめる。問題のない項目は入らない
    static func validate(_ draft: FeedbackDraft) -> [FeedbackField: FieldProblem] {
        var problems: [FeedbackField: FieldProblem] = [:]
        for field in activeFields(of: draft) {
            let value = draft.value(for: field)
            if value.isEmpty {
                if field.isRequired { problems[field] = .missing }
            } else if let limit = field.limit, FeedbackLimits.count(value) > limit {
                problems[field] = .tooLong(limit: limit)
            }
        }
        return problems
    }

    /// 送る fields を作る。いまの種類の項目だけを入れ、書かなかった任意の項目は入れない
    static func fields(for draft: FeedbackDraft) -> [String: String] {
        var fields: [String: String] = [:]
        for field in draft.kind.fields {
            let value = draft.value(for: field)
            if !value.isEmpty { fields[field.rawValue] = value }
        }
        return fields
    }

    /// 自動で付ける情報を作る。不具合では版・macOS・Mac とアプリの設定、改善の依頼では版だけ。
    /// 仕様の上限（20 個・名前 60 文字・値 200 文字）を超える分は切る
    static func context(
        for kind: FeedbackKind,
        system: SystemInfo,
        settings: [FeedbackSetting]
    ) -> [ContextItem] {
        var items = [ContextItem(name: "版", value: system.versionText)]
        if kind == .bug {
            items.append(ContextItem(name: "macOS", value: system.osVersion))
            items.append(ContextItem(name: "Mac", value: system.macKind))
            items += settings.map { ContextItem(name: $0.name, value: $0.value) }
        }
        return items.prefix(FeedbackLimits.contextCountMax).map {
            ContextItem(
                name: FeedbackLimits.prefix($0.name, FeedbackLimits.contextNameMax),
                value: FeedbackLimits.prefix($0.value, FeedbackLimits.contextValueMax)
            )
        }
    }

    /// 送る中身（report の JSON）を組み立てる
    static func payload(
        draft: FeedbackDraft,
        appID: String,
        context: [ContextItem],
        clientID: String
    ) -> ReportPayload {
        ReportPayload(
            app: appID,
            kind: draft.kind,
            title: draft.value(for: .title),
            fields: fields(for: draft),
            context: context,
            clientId: clientID
        )
    }
}
