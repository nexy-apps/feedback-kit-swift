import Foundation
import Testing
@testable import FeedbackKit

/// multipart/form-data の 1 つの部分（テストで読み直すため）
struct Part {
    var headers: [String: String]
    var body: Data

    var disposition: String { headers["content-disposition"] ?? "" }
    var contentType: String { headers["content-type"] ?? "" }
}

/// multipart/form-data の本文を、区切りで分けて読み直す
func parseMultipart(_ data: Data, boundary: String) throws -> [Part] {
    let delimiter = Data("--\(boundary)".utf8)
    let crlf = Data("\r\n".utf8)
    var parts: [Part] = []
    var cursor = try #require(data.range(of: delimiter)).upperBound
    while true {
        // 区切りのすぐあとが -- なら終わり
        if data[cursor..<min(cursor + 2, data.endIndex)] == Data("--".utf8) {
            #expect(data[(cursor + 2)...] == crlf, "終わりの区切りのあとは改行だけ")
            break
        }
        #expect(data[cursor..<cursor + 2] == crlf)
        cursor += 2
        let headerEnd = try #require(data.range(of: Data("\r\n\r\n".utf8), in: cursor..<data.endIndex))
        let headerText = try #require(String(data: data[cursor..<headerEnd.lowerBound], encoding: .utf8))
        var headers: [String: String] = [:]
        for line in headerText.components(separatedBy: "\r\n") {
            let pair = line.split(separator: ":", maxSplits: 1)
            headers[pair[0].lowercased()] = pair[1].trimmingCharacters(in: .whitespaces)
        }
        let next = try #require(data.range(of: crlf + delimiter, in: headerEnd.upperBound..<data.endIndex))
        parts.append(Part(headers: headers, body: Data(data[headerEnd.upperBound..<next.lowerBound])))
        cursor = next.upperBound
    }
    return parts
}

/// リクエストの Content-Type から区切りを読み、本文を部分に分ける
func parseMultipart(_ body: Data, contentType: String?) throws -> [Part] {
    let prefix = "multipart/form-data; boundary="
    let contentType = try #require(contentType)
    #expect(contentType.hasPrefix(prefix))
    return try parseMultipart(body, boundary: String(contentType.dropFirst(prefix.count)))
}

/// 送るリクエストの本文を部分に分ける
func parseMultipart(request: URLRequest) throws -> [Part] {
    try parseMultipart(try #require(request.httpBody), contentType: request.value(forHTTPHeaderField: "Content-Type"))
}

struct MultipartTests {
    static func samplePayload() -> ReportPayload {
        ReportBuilder.payload(
            draft: ValidationTests.filledBug(),
            appID: "app.nexy.Pinshelf",
            context: [ContextItem(name: "版", value: "0.1.0（1）")],
            clientID: "6f1c0000-0000-4000-8000-000000000000"
        )
    }

    @Test func reportとimageの部分を順に並べる() throws {
        let json = try Self.samplePayload().jsonData()
        let images = [Data([0xFF, 0xD8, 0xFF, 0x01]), Data([0xFF, 0xD8, 0xFF, 0x02]), Data([0xFF, 0xD8, 0xFF, 0x03])]
        let body = MultipartBody.make(reportJSON: json, images: images, boundary: "TEST-BOUNDARY")

        #expect(body.contentType == "multipart/form-data; boundary=TEST-BOUNDARY")
        let parts = try parseMultipart(body.data, boundary: "TEST-BOUNDARY")
        #expect(parts.count == 4)

        #expect(parts[0].disposition == "form-data; name=\"report\"")
        #expect(parts[0].contentType == "application/json")
        #expect(parts[0].body == json)

        for index in 0..<3 {
            let part = parts[index + 1]
            // 元のファイル名は送らず、決まった名前にする
            #expect(part.disposition == "form-data; name=\"image\"; filename=\"image-\(index + 1).jpg\"")
            #expect(part.contentType == "image/jpeg")
            #expect(part.body == images[index])
        }
    }

    @Test func 画像がなければreportだけ() throws {
        let json = try Self.samplePayload().jsonData()
        let body = MultipartBody.make(reportJSON: json, images: [], boundary: "B")
        let parts = try parseMultipart(body.data, boundary: "B")
        #expect(parts.count == 1)
        #expect(parts[0].body == json)
    }

    @Test func 区切りは毎回変わる() {
        #expect(MultipartBody.makeBoundary() != MultipartBody.makeBoundary())
    }

    @Test func 送るリクエストの形() throws {
        let endpoint = try #require(URL(string: "https://feedback.example.workers.dev"))
        let request = try ReportRequest.make(endpoint: endpoint, payload: Self.samplePayload(), images: [Data([0xFF, 0xD8, 0xFF])])

        #expect(request.httpMethod == "POST")
        #expect(request.url?.absoluteString == "https://feedback.example.workers.dev/api/reports")
        #expect(request.timeoutInterval == 30)
        #expect(request.value(forHTTPHeaderField: "Accept") == "application/json")
        let parts = try parseMultipart(request: request)
        #expect(parts.map(\.disposition) == [
            "form-data; name=\"report\"",
            "form-data; name=\"image\"; filename=\"image-1.jpg\"",
        ])
    }

    @Test(arguments: [
        ("https://feedback.example.workers.dev", "https://feedback.example.workers.dev/api/reports"),
        ("https://feedback.example.workers.dev/", "https://feedback.example.workers.dev/api/reports"),
        ("http://localhost:8787", "http://localhost:8787/api/reports"),
        ("https://feedback.example.workers.dev/api/reports", "https://feedback.example.workers.dev/api/reports"),
    ])
    func 受け口のURL(endpoint: String, expected: String) throws {
        let url = try #require(URL(string: endpoint))
        #expect(ReportRequest.reportsURL(endpoint: url).absoluteString == expected)
    }
}
