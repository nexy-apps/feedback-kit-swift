import Foundation

/// 送る種類（不具合か改善の依頼か）
enum FeedbackKind: String, Codable, CaseIterable, Sendable {
    case bug
    case request

    /// タブに出す名前（画面の言語で）
    var label: String {
        switch self {
        case .bug: localized("不具合")
        case .request: localized("改善の依頼")
        }
    }

    /// この種類のタブに並べる項目（題名を除く。並べる順）
    var fields: [FeedbackField] {
        switch self {
        case .bug: [.steps, .actual, .expected, .frequency]
        case .request: [.want, .benefit]
        }
    }
}

/// 不具合の起きる頻度
enum Frequency: String, Codable, CaseIterable, Sendable {
    case always
    case sometimes
    case once

    var label: String {
        switch self {
        case .always: localized("毎回")
        case .sometimes: localized("ときどき")
        case .once: localized("一度だけ")
        }
    }
}

/// 自動で付ける情報の 1 行（{name, value}）
struct ContextItem: Codable, Equatable, Sendable {
    var name: String
    var value: String
}

/// フォームの項目。キーは送る中身の fields の名前と同じ（title だけは fields の外）
enum FeedbackField: String, CaseIterable, Sendable {
    case title
    case steps
    case actual
    case expected
    case frequency
    case want
    case benefit

    /// 画面に出す名前（画面の言語で。送る中身には使わない）
    var label: String {
        switch self {
        case .title: localized("題名")
        case .steps: localized("何をしたら")
        case .actual: localized("何が起きたか")
        case .expected: localized("どうなってほしかったか")
        case .frequency: localized("起きる頻度")
        case .want: localized("どうなってほしいか")
        case .benefit: localized("あると何が楽になるか")
        }
    }

    /// 書かないと送れない項目か
    var isRequired: Bool {
        switch self {
        case .expected, .benefit: false
        case .title, .steps, .actual, .frequency, .want: true
        }
    }

    /// 文字数の上限（選ぶ項目の起きる頻度にはない）
    var limit: Int? {
        switch self {
        case .title: FeedbackLimits.titleMax
        case .frequency: nil
        case .steps, .actual, .expected, .want, .benefit: FeedbackLimits.textMax
        }
    }

    /// 文で書く項目なら、書きかけの中の場所（起きる頻度は選ぶ項目なので nil）
    var textKeyPath: WritableKeyPath<FeedbackDraft, String>? {
        switch self {
        case .title: \.title
        case .steps: \.steps
        case .actual: \.actual
        case .expected: \.expected
        case .want: \.want
        case .benefit: \.benefit
        case .frequency: nil
        }
    }
}

/// 書きかけの中身。タブを切り替えても両方の種類の中身をとっておく（題名は共通）
struct FeedbackDraft: Equatable, Sendable {
    var kind: FeedbackKind = .bug
    var title = ""
    var steps = ""
    var actual = ""
    var expected = ""
    var frequency: Frequency?
    var want = ""
    var benefit = ""

    /// 項目の送る値。文は前後の空白と改行を消したもの、起きる頻度は送る名前（always など）。
    /// 書いていなければ空
    func value(for field: FeedbackField) -> String {
        guard let keyPath = field.textKeyPath else { return frequency?.rawValue ?? "" }
        return self[keyPath: keyPath].trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// POST /api/reports の report の部分（JSON）
struct ReportPayload: Encodable, Equatable, Sendable {
    /// 形の版。形を変えるときに上げる
    var schemaVersion = 1
    var app: String
    /// この部品は macOS のアプリ向けなので、いつも macos
    var platform = "macos"
    var kind: FeedbackKind
    var title: String
    var fields: [String: String]
    var context: [ContextItem]
    var clientId: String

    /// JSON にする。キーの順を決めておく（テストで比べやすくするため）
    func jsonData() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }
}

/// 中継が受け付けたときの返事（201）
struct AcceptedReport: Equatable, Sendable {
    var reportId: String?
    var issueNumber: Int?
    /// 非公開のリポジトリのアプリでは nil
    var issueUrl: URL?
}
