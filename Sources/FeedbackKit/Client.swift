import Foundation

/// 通信の部分。テストでは偽物に差し替える
protocol FeedbackTransport: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, URLResponse)
}

/// URLSession で送る（本物）
struct URLSessionTransport: FeedbackTransport {
    let session: URLSession

    init(session: URLSession = URLSessionTransport.makeSession()) {
        self.session = session
    }

    /// クッキーやキャッシュを残さず、30 秒で打ち切るセッション
    static func makeSession(protocolClasses: [AnyClass]? = nil) -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = ReportRequest.timeout
        configuration.timeoutIntervalForResource = ReportRequest.timeout
        configuration.waitsForConnectivity = false
        if let protocolClasses { configuration.protocolClasses = protocolClasses }
        return URLSession(configuration: configuration)
    }

    func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        try await session.data(for: request)
    }
}

/// 中継に送る
struct FeedbackClient: Sendable {
    let transport: any FeedbackTransport

    init(transport: any FeedbackTransport = URLSessionTransport()) {
        self.transport = transport
    }

    func submit(endpoint: URL, payload: ReportPayload, images: [Data]) async -> Result<AcceptedReport, SubmissionFailure> {
        let request: URLRequest
        do {
            request = try ReportRequest.make(endpoint: endpoint, payload: payload, images: images)
        } catch {
            return .failure(.invalidRequest(fields: [:]))
        }
        do {
            let (data, response) = try await transport.send(request)
            guard let http = response as? HTTPURLResponse else {
                return .failure(.unexpected(status: 0, code: nil))
            }
            return ResponseParser.parse(data: data, response: http)
        } catch {
            return .failure(ResponseParser.failure(for: error))
        }
    }
}

/// clientId（回数の上限に使う、でたらめな ID）をとっておく
struct ClientIDStore {
    static let key = "app.nexy.feedback-kit.client-id"
    let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// とっておいた ID を返す。まだなければ（初めて送るときは）作ってとっておく
    func clientID() -> String {
        if let saved = defaults.string(forKey: Self.key), UUID(uuidString: saved) != nil {
            return saved
        }
        let id = UUID().uuidString.lowercased()
        defaults.set(id, forKey: Self.key)
        return id
    }
}
