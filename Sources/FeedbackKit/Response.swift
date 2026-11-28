import Foundation

/// 送れなかった理由（仕様の 4 の節の code と、通信の失敗）
enum SubmissionFailure: Error, Equatable, Sendable {
    /// 400 invalid_request。fields は {"title":"too_long"} のような項目ごとの理由
    case invalidRequest(fields: [String: String])
    /// 403 unknown_app
    case unknownApp
    /// 403 platform_not_allowed
    case platformNotAllowed
    /// 403 origin_not_allowed・turnstile_failed（ウェブから送るときのもの。アプリには来ないはず）
    case forbidden(code: String)
    /// 413 too_large
    case tooLarge
    /// 415 unsupported_image
    case unsupportedImage
    /// 429 rate_limited。retryAfter は Retry-After の秒数
    case rateLimited(retryAfter: Int?)
    /// 502 upstream_failed
    case upstreamFailed
    /// 知らない code や、JSON でない返事
    case unexpected(status: Int, code: String?)
    /// 30 秒で打ち切った
    case timedOut
    /// インターネットにつながっていない
    case offline
    /// 中継につながらない（URL の間違い・中継が止まっているなど）
    case cannotReach
    /// そのほかの通信の失敗
    case network(code: Int)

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

/// 中継の返事を読む（仕様の 4 の節）
enum ResponseParser {
    /// 受け付けたときの本文。項目ごとに読み、型の違う項目は無いものとして扱う
    private struct SuccessBody: Decodable {
        var ok: Bool?
        var reportId: String?
        var issueNumber: Int?
        var issueUrl: String?

        enum CodingKeys: String, CodingKey { case ok, reportId, issueNumber, issueUrl }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            ok = try? container.decodeIfPresent(Bool.self, forKey: .ok)
            reportId = try? container.decodeIfPresent(String.self, forKey: .reportId)
            issueNumber = try? container.decodeIfPresent(Int.self, forKey: .issueNumber)
            issueUrl = try? container.decodeIfPresent(String.self, forKey: .issueUrl)
        }
    }

    /// 断られたときの本文。code だけでも読めるよう、項目ごとに読む
    private struct ErrorBody: Decodable {
        var code: String?
        var fields: [String: String] = [:]

        enum RootKeys: String, CodingKey { case error }
        enum ErrorKeys: String, CodingKey { case code, fields }

        init(from decoder: any Decoder) throws {
            let root = try decoder.container(keyedBy: RootKeys.self)
            let error = try root.nestedContainer(keyedBy: ErrorKeys.self, forKey: .error)
            code = try? error.decodeIfPresent(String.self, forKey: .code)
            // fields の値は文字か、文字の並び（並びなら最初のもの）として読む
            if let strings = try? error.decodeIfPresent([String: String].self, forKey: .fields) {
                fields = strings
            } else if let lists = try? error.decodeIfPresent([String: [String]].self, forKey: .fields) {
                fields = lists.mapValues { $0.first ?? "" }
            }
        }
    }

    static func parse(data: Data, response: HTTPURLResponse) -> Result<AcceptedReport, SubmissionFailure> {
        let status = response.statusCode

        if (200..<300).contains(status) {
            // 受け付けたと分かるのは、JSON で ok が true のときだけ。
            // JSON でない 2xx（ログインの画面や、別のサイトに送ってしまったときなど）は失敗にする
            guard let body = try? JSONDecoder().decode(SuccessBody.self, from: data), body.ok == true else {
                return .failure(.unexpected(status: status, code: nil))
            }
            return .success(AcceptedReport(
                reportId: body.reportId,
                issueNumber: body.issueNumber,
                issueUrl: body.issueUrl.flatMap(URL.init(string:))
            ))
        }

        let body = try? JSONDecoder().decode(ErrorBody.self, from: data)
        let code = body?.code
        switch code {
        case "invalid_request": return .failure(.invalidRequest(fields: body?.fields ?? [:]))
        case "unknown_app": return .failure(.unknownApp)
        case "platform_not_allowed": return .failure(.platformNotAllowed)
        case "origin_not_allowed", "turnstile_failed": return .failure(.forbidden(code: code ?? ""))
        case "too_large": return .failure(.tooLarge)
        case "unsupported_image": return .failure(.unsupportedImage)
        case "rate_limited": return .failure(.rateLimited(retryAfter: retryAfter(response)))
        case "upstream_failed": return .failure(.upstreamFailed)
        case nil:
            // JSON でない返事（中継の手前で断られたときなど）は、状態の番号で読む
            switch status {
            case 400: return .failure(.invalidRequest(fields: [:]))
            case 413: return .failure(.tooLarge)
            case 415: return .failure(.unsupportedImage)
            case 429: return .failure(.rateLimited(retryAfter: retryAfter(response)))
            case 502: return .failure(.upstreamFailed)
            default: return .failure(.unexpected(status: status, code: nil))
            }
        default:
            return .failure(.unexpected(status: status, code: code))
        }
    }

    /// Retry-After（秒）を読む
    static func retryAfter(_ response: HTTPURLResponse) -> Int? {
        guard let value = response.value(forHTTPHeaderField: "Retry-After") else { return nil }
        return Int(value.trimmingCharacters(in: .whitespaces))
    }

    /// 通信の失敗を理由に置き換える
    static func failure(for error: any Error) -> SubmissionFailure {
        guard let urlError = error as? URLError else { return .network(code: -1) }
        switch urlError.code {
        case .timedOut:
            return .timedOut
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff:
            return .offline
        case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed, .badURL, .unsupportedURL:
            return .cannotReach
        default:
            return .network(code: urlError.errorCode)
        }
    }
}
