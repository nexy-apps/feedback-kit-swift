import Foundation

/// 送れなかった理由を、利用者に見せる日本語の文にする（仕様の 4 の節の code ごと）
extension SubmissionFailure {
    /// 利用者に見せる文
    var message: String {
        switch self {
        case .invalidRequest(let fields):
            let names = fields.keys.sorted().map(Self.fieldName)
            if names.isEmpty {
                return "送る中身に合わないところがありました。書いた中身を確かめてから、もう一度送ってください。"
            }
            return "「\(names.joined(separator: "」「"))」に合わないところがありました。直してから、もう一度送ってください。"
        case .unknownApp, .platformNotAllowed, .forbidden:
            return "このアプリからの送信は、いまは受け付けていません。アプリを新しい版にしてから、もう一度送ってください。"
        case .tooLarge:
            return "画像が大きすぎるため送れませんでした。画像を減らしてから、もう一度送ってください。"
        case .unsupportedImage:
            return "画像を受け付けられませんでした。画像を外すか、別の画像にしてから、もう一度送ってください。"
        case .rateLimited(let retryAfter):
            if let retryAfter, retryAfter > 0 {
                return "続けて送られたため、いまは受け付けられません。しばらくしてから送ってください（\(Self.waitText(seconds: retryAfter))ほど）。"
            }
            return "続けて送られたため、いまは受け付けられません。しばらくしてから送ってください。"
        case .upstreamFailed:
            return "受け付けの途中で失敗しました。少し待ってから、もう一度送ってください。"
        case .unexpected(let status, let code):
            let detail = code.map { "\(status)・\($0)" } ?? "\(status)"
            return "送れませんでした（\(detail)）。少し待ってから、もう一度送ってください。"
        case .timedOut:
            return "時間内に送り終わりませんでした。通信の具合を確かめて、もう一度送ってください。"
        case .offline:
            return "インターネットにつながっていません。つながってから、もう一度送ってください。"
        case .cannotReach:
            return "受け付けの窓口につながりませんでした。少し待ってから、もう一度送ってください。"
        case .network(let code):
            return "通信に失敗しました（\(code)）。もう一度送ってください。"
        }
    }

    /// invalid_request の fields の名前を画面の言葉にする
    static func fieldName(_ key: String) -> String {
        if let field = FeedbackField(rawValue: key) { return field.label }
        switch key {
        case "context": return "一緒に送る情報"
        case "image": return "画像"
        default: return key
        }
    }

    /// 待つ時間の目安を書く（例 3 分）
    static func waitText(seconds: Int) -> String {
        if seconds < 60 { return "\(seconds) 秒" }
        let minutes = (seconds + 59) / 60
        if minutes < 60 { return "\(minutes) 分" }
        let hours = (minutes + 59) / 60
        return "\(hours) 時間"
    }
}
