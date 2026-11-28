import Foundation

/// 送る種類（不具合か改善の依頼か）
enum FeedbackKind: String, Codable, CaseIterable, Sendable {
    case bug
    case request

    /// タブに出す名前
    var label: String {
        switch self {
        case .bug: "不具合"
        case .request: "改善の依頼"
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
        case .always: "毎回"
        case .sometimes: "ときどき"
        case .once: "一度だけ"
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

    /// 画面に出す名前
    var label: String {
        switch self {
        case .title: "題名"
        case .steps: "何をしたら"
        case .actual: "何が起きたか"
        case .expected: "どうなってほしかったか"
        case .frequency: "起きる頻度"
        case .want: "どうなってほしいか"
        case .benefit: "あると何が楽になるか"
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

    /// 何も書いていないか（ウインドウを閉じるときの判断などに使う）
    var isEmpty: Bool {
        [title, steps, actual, expected, want, benefit].allSatisfy {
            $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        } && frequency == nil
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
