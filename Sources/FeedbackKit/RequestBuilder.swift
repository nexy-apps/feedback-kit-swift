import Foundation

/// multipart/form-data の本文を作る（仕様の 3 の節）
struct MultipartBody: Sendable {
    let boundary: String
    let data: Data

    var contentType: String { "multipart/form-data; boundary=\(boundary)" }

    /// report（JSON）と image（JPEG。0〜3 枚）から本文を作る。
    /// 画像のファイル名は image-1.jpg のような決まった名前にする（元のファイル名は送らない）
    static func make(reportJSON: Data, images: [Data], boundary: String = makeBoundary()) -> MultipartBody {
        var body = Data()
        func append(_ text: String) { body.append(Data(text.utf8)) }

        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"report\"\r\n")
        append("Content-Type: application/json\r\n\r\n")
        body.append(reportJSON)
        append("\r\n")

        for (index, image) in images.enumerated() {
            append("--\(boundary)\r\n")
            append("Content-Disposition: form-data; name=\"image\"; filename=\"image-\(index + 1).jpg\"\r\n")
            append("Content-Type: image/jpeg\r\n\r\n")
            body.append(image)
            append("\r\n")
        }
        append("--\(boundary)--\r\n")
        return MultipartBody(boundary: boundary, data: body)
    }

    /// 本文に出てこない区切りの文字列
    static func makeBoundary() -> String {
        "FeedbackKit-\(UUID().uuidString)"
    }
}

/// 送る URLRequest を作る
enum ReportRequest {
    /// 打ち切るまでの秒数
    static let timeout: TimeInterval = 30

    /// 中継の URL（例 https://feedback.example.workers.dev）から受け口の URL を作る。
    /// すでに /api/reports で終わっていれば、そのまま使う
    static func reportsURL(endpoint: URL) -> URL {
        if endpoint.path.hasSuffix("/api/reports") { return endpoint }
        return endpoint.appending(path: "api/reports")
    }

    static func make(endpoint: URL, payload: ReportPayload, images: [Data]) throws -> URLRequest {
        let body = MultipartBody.make(reportJSON: try payload.jsonData(), images: images)
        var request = URLRequest(url: reportsURL(endpoint: endpoint), timeoutInterval: timeout)
        request.httpMethod = "POST"
        request.setValue(body.contentType, forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = body.data
        return request
    }
}
