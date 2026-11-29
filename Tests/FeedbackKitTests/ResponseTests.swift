import Foundation
import Testing
@testable import FeedbackKit

/// 返事の読み取り（仕様の 4 の節の code ごと）。知らせの文は日本語で確かめる
@Suite(.language("ja"))
struct ResponseTests {
    static let url = URL(string: "https://feedback.example.workers.dev/api/reports")!

    static func response(_ status: Int, headers: [String: String] = [:]) -> HTTPURLResponse {
        HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!
    }

    static func parse(_ status: Int, _ json: String, headers: [String: String] = [:]) -> Result<AcceptedReport, SubmissionFailure> {
        ResponseParser.parse(data: Data(json.utf8), response: response(status, headers: headers))
    }

    static func errorJSON(_ code: String) -> String {
        #"{"ok":false,"error":{"code":"\#(code)","message":"dev message"}}"#
    }

    @Test func 受け付けた() {
        let result = Self.parse(201, #"{"ok":true,"reportId":"k3f9abcdefgh1234","issueNumber":12,"issueUrl":"https://github.com/nexy-apps/pinshelf/issues/12"}"#)
        #expect(result == .success(AcceptedReport(
            reportId: "k3f9abcdefgh1234",
            issueNumber: 12,
            issueUrl: URL(string: "https://github.com/nexy-apps/pinshelf/issues/12")
        )))
    }

    @Test func 非公開のリポジトリならissueUrlはnull() {
        let result = Self.parse(201, #"{"ok":true,"reportId":"k3f9abcdefgh1234","issueNumber":3,"issueUrl":null}"#)
        #expect(result == .success(AcceptedReport(reportId: "k3f9abcdefgh1234", issueNumber: 3, issueUrl: nil)))
    }

    @Test func JSONでない2xxは受け付けたことにしない() {
        // ログインの画面や、別のサイトに送ってしまったとき
        #expect(Self.parse(200, "<html>login</html>") == .failure(.unexpected(status: 200, code: nil)))
        #expect(Self.parse(201, "") == .failure(.unexpected(status: 201, code: nil)))
        #expect(Self.parse(200, #"{"hello":"world"}"#) == .failure(.unexpected(status: 200, code: nil)))
    }

    @Test func 型の違う項目があっても読める() {
        // issueNumber が文字でも、受け付けたことは分かる
        let accepted = Self.parse(201, #"{"ok":true,"reportId":"r","issueNumber":"12","issueUrl":null}"#)
        #expect(accepted == .success(AcceptedReport(reportId: "r", issueNumber: nil, issueUrl: nil)))
        // fields の値が並びでも読める
        let invalid = Self.parse(400, #"{"ok":false,"error":{"code":"invalid_request","fields":{"title":["too_long"]}}}"#)
        #expect(invalid == .failure(.invalidRequest(fields: ["title": "too_long"])))
        // fields の形が分からなくても code は読める
        let unknown = Self.parse(403, #"{"ok":false,"error":{"code":"unknown_app","fields":42}}"#)
        #expect(unknown == .failure(.unknownApp))
    }

    @Test func 中身の形が違う() {
        let result = Self.parse(400, #"{"ok":false,"error":{"code":"invalid_request","message":"…","fields":{"title":"too_long","steps":"missing"}}}"#)
        #expect(result == .failure(.invalidRequest(fields: ["title": "too_long", "steps": "missing"])))
        guard case .failure(let failure) = result else { return }
        #expect(failure.message.contains("「何をしたら」、「題名」"))
    }

    @Test(arguments: [
        (403, "unknown_app", SubmissionFailure.unknownApp),
        (403, "platform_not_allowed", .platformNotAllowed),
        (403, "origin_not_allowed", .forbidden(code: "origin_not_allowed")),
        (403, "turnstile_failed", .forbidden(code: "turnstile_failed")),
        (413, "too_large", .tooLarge),
        (415, "unsupported_image", .unsupportedImage),
        (429, "rate_limited", .rateLimited(retryAfter: nil)),
        (502, "upstream_failed", .upstreamFailed),
    ])
    func codeごとの理由(status: Int, code: String, expected: SubmissionFailure) {
        #expect(Self.parse(status, Self.errorJSON(code)) == .failure(expected))
    }

    @Test func 回数の上限はRetryAfterを読む() {
        let result = Self.parse(429, Self.errorJSON("rate_limited"), headers: ["Retry-After": "120"])
        #expect(result == .failure(.rateLimited(retryAfter: 120)))
        guard case .failure(let failure) = result else { return }
        #expect(failure.message.contains("しばらくしてから送ってください"))
        #expect(failure.message.contains("2 分"))
    }

    @Test func 知らないcodeは番号とcodeを見せる() {
        let result = Self.parse(500, Self.errorJSON("something_new"))
        #expect(result == .failure(.unexpected(status: 500, code: "something_new")))
        guard case .failure(let failure) = result else { return }
        #expect(failure.message.contains("500・something_new"))
    }

    @Test(arguments: [
        (429, SubmissionFailure.rateLimited(retryAfter: nil)),
        (413, .tooLarge),
        (502, .upstreamFailed),
        (404, .unexpected(status: 404, code: nil)),
        (500, .unexpected(status: 500, code: nil)),
    ])
    func JSONでない返事は番号で読む(status: Int, expected: SubmissionFailure) {
        #expect(Self.parse(status, "<html>error</html>") == .failure(expected))
    }

    @Test func 通信の失敗() {
        #expect(ResponseParser.failure(for: URLError(.timedOut)) == .timedOut)
        #expect(ResponseParser.failure(for: URLError(.notConnectedToInternet)) == .offline)
        #expect(ResponseParser.failure(for: URLError(.cannotConnectToHost)) == .cannotReach)
        #expect(ResponseParser.failure(for: URLError(.badServerResponse)) == .network(code: URLError.badServerResponse.rawValue))
    }

    @Test func どの理由にも日本語の文がある() {
        let failures: [SubmissionFailure] = [
            .invalidRequest(fields: [:]), .unknownApp, .platformNotAllowed, .forbidden(code: "x"),
            .tooLarge, .unsupportedImage, .rateLimited(retryAfter: nil), .rateLimited(retryAfter: 30),
            .upstreamFailed, .unexpected(status: 500, code: nil), .timedOut, .offline, .cannotReach, .network(code: -1),
        ]
        for failure in failures {
            #expect(failure.message.hasSuffix("。"), "\(failure)")
        }
    }

    @Test func 待つ時間の書き方() {
        #expect(SubmissionFailure.waitText(seconds: 30) == "30 秒")
        #expect(SubmissionFailure.waitText(seconds: 61) == "2 分")
        #expect(SubmissionFailure.waitText(seconds: 7_200) == "2 時間")
    }
}
