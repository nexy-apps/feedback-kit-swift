import Foundation

// 送る中身の型に、画面に出す名前と文を足す（いまの画面の言語で引く）。
// 送る中身を扱うところ（Report.swift・ReportBuilder.swift）には画面の言葉を置かないため、ここに分ける

extension FeedbackKind {
    /// タブに出す名前
    var label: String {
        switch self {
        case .bug: localized("不具合")
        case .request: localized("改善の依頼")
        }
    }
}

extension Frequency {
    /// 選択肢に出す名前（送る値は rawValue の always など）
    var label: String {
        switch self {
        case .always: localized("毎回")
        case .sometimes: localized("ときどき")
        case .once: localized("一度だけ")
        }
    }
}

extension FeedbackField {
    /// 項目の見出しに出す名前（送る中身には使わない）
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
}

extension FieldProblem {
    /// 項目の下に出す文
    var message: String {
        switch self {
        case .missing: localized("書いてください")
        case .tooLong(let limit): localized("\(limit) 文字までにしてください")
        }
    }
}
