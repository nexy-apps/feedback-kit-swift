import Foundation
import Testing
@testable import FeedbackKit

/// 鍵をかけて読み書きする入れ物（macOS 14 でも使えるよう NSLock で作る）
final class Locked<Value>: @unchecked Sendable {
    private var value: Value
    private let lock = NSLock()

    init(_ value: Value) { self.value = value }

    func withLock<T>(_ body: (inout Value) throws -> T) rethrows -> T {
        lock.lock()
        defer { lock.unlock() }
        return try body(&value)
    }
}

/// 偽物の通信。送られたリクエストをとっておき、決めた返事を返す
final class FakeTransport: FeedbackTransport {
    enum Reply: Sendable {
        case http(status: Int, body: String, headers: [String: String])
        case error(URLError)
    }

    private let state: Locked<(replies: [Reply], requests: [URLRequest])>
    /// 送っている最中に呼ぶ（送っている間の画面の状態を確かめるため）
    let onSend: (@Sendable () async -> Void)?

    init(_ replies: [Reply], onSend: (@Sendable () async -> Void)? = nil) {
        state = Locked((replies, []))
        self.onSend = onSend
    }

    var requests: [URLRequest] { state.withLock { $0.requests } }

    func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        let reply = state.withLock { state -> Reply in
            state.requests.append(request)
            return state.replies.isEmpty ? .http(status: 500, body: "", headers: [:]) : state.replies.removeFirst()
        }
        await onSend?()
        switch reply {
        case .http(let status, let body, let headers):
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!
            return (Data(body.utf8), response)
        case .error(let error):
            throw error
        }
    }

    static let acceptedBody = #"{"ok":true,"reportId":"k3f9abcdefgh1234","issueNumber":12,"issueUrl":"https://github.com/nexy-apps/pinshelf/issues/12"}"#
}

/// URLSession の通信を差し替える（本物の URLSessionTransport を、中継なしで試すため）
final class StubURLProtocol: URLProtocol {
    struct Captured: Sendable {
        var request: URLRequest
        var body: Data
    }

    static let captured = Locked<[Captured]>([])

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        // URLSession は本文を httpBodyStream に移すので、そこから読む
        var body = request.httpBody ?? Data()
        if let stream = request.httpBodyStream {
            stream.open()
            var buffer = [UInt8](repeating: 0, count: 64 * 1024)
            while stream.hasBytesAvailable {
                let count = stream.read(&buffer, maxLength: buffer.count)
                if count <= 0 { break }
                body.append(buffer, count: count)
            }
            stream.close()
        }
        Self.captured.withLock { $0.append(Captured(request: request, body: body)) }

        let response = HTTPURLResponse(
            url: request.url!, statusCode: 201, httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/json"]
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(FakeTransport.acceptedBody.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

struct ClientTests {
    static let endpoint = URL(string: "https://feedback.example.workers.dev")!

    @Test func 偽物の通信で送って返事を読む() async throws {
        let transport = FakeTransport([.http(status: 201, body: FakeTransport.acceptedBody, headers: [:])])
        let client = FeedbackClient(transport: transport)
        let result = await client.submit(endpoint: Self.endpoint, payload: MultipartTests.samplePayload(), images: [])
        #expect(result == .success(AcceptedReport(
            reportId: "k3f9abcdefgh1234", issueNumber: 12,
            issueUrl: URL(string: "https://github.com/nexy-apps/pinshelf/issues/12")
        )))
        #expect(transport.requests.count == 1)
        #expect(transport.requests[0].url?.path == "/api/reports")
    }

    @Test func 通信の失敗を理由にする() async {
        let transport = FakeTransport([.error(URLError(.timedOut))])
        let result = await FeedbackClient(transport: transport)
            .submit(endpoint: Self.endpoint, payload: MultipartTests.samplePayload(), images: [])
        #expect(result == .failure(.timedOut))
    }

    @Test func 本物のURLSessionで本文がそのまま届く() async throws {
        let session = URLSessionTransport.makeSession(protocolClasses: [StubURLProtocol.self])
        #expect(session.configuration.timeoutIntervalForRequest == 30)
        #expect(session.configuration.timeoutIntervalForResource == 30)

        let image = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10])
        let payload = MultipartTests.samplePayload()
        let result = await FeedbackClient(transport: URLSessionTransport(session: session))
            .submit(endpoint: Self.endpoint, payload: payload, images: [image])
        #expect((try? result.get())?.issueNumber == 12)

        let captured = try #require(StubURLProtocol.captured.withLock { $0.last })
        #expect(captured.request.httpMethod == "POST")
        let contentType = try #require(captured.request.value(forHTTPHeaderField: "Content-Type"))
        let boundary = String(contentType.dropFirst("multipart/form-data; boundary=".count))
        let parts = try parseMultipart(captured.body, boundary: boundary)
        #expect(parts.count == 2)
        #expect(parts[0].body == (try payload.jsonData()))
        #expect(parts[1].body == image)
    }
}

/// clientId のとっておき方
struct ClientIDStoreTests {
    static func makeDefaults() -> UserDefaults {
        let name = "FeedbackKitTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func 初めてのときに作り次からは同じものを返す() throws {
        let defaults = Self.makeDefaults()
        #expect(defaults.string(forKey: ClientIDStore.key) == nil)
        let store = ClientIDStore(defaults: defaults)
        let first = store.clientID()
        #expect(UUID(uuidString: first) != nil)
        #expect(defaults.string(forKey: ClientIDStore.key) == first)
        #expect(store.clientID() == first)
        #expect(ClientIDStore(defaults: defaults).clientID() == first)
    }

    @Test func 形の違う値は作り直す() {
        let defaults = Self.makeDefaults()
        defaults.set("not-a-uuid", forKey: ClientIDStore.key)
        let id = ClientIDStore(defaults: defaults).clientID()
        #expect(UUID(uuidString: id) != nil)
    }
}
