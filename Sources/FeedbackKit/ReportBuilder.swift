import Foundation

/// 項目の問題
enum FieldProblem: Equatable, Sendable {
    /// 書いていない（要る項目）
    case missing
    /// 長すぎる
    case tooLong(limit: Int)

    /// 画面に出す文
    var message: String {
        switch self {
        case .missing: localized("書いてください")
        case .tooLong(let limit): localized("\(limit) 文字までにしてください")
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

    /// 自動で付ける情報を作る。版・macOS・Mac と、アプリの設定を並べる。
    /// 不具合・改善の依頼のどちらでも同じものを付ける（2026-11-29 に決まりを変えた）。
    /// 仕様の上限（20 個・名前 60 文字・値 200 文字）を超える分は切る
    static func context(system: SystemInfo, settings: [FeedbackSetting]) -> [ContextItem] {
        let items = [
            ContextItem(name: "版", value: system.versionText),
            ContextItem(name: "macOS", value: system.osVersion),
            ContextItem(name: "Mac", value: system.macKind),
        ] + settings.map { ContextItem(name: $0.name, value: $0.value) }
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
