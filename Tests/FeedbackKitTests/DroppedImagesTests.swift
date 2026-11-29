import AppKit
import Testing
import UniformTypeIdentifiers
@testable import FeedbackKit

/// ドロップされたものから、添付する画像を取り出す
@MainActor
struct DroppedImagesTests {
    /// ドロップされたものを読み、渡された画像の元を集める（届くまで 2 秒まで待つ）
    static func load(_ providers: [NSItemProvider], expecting count: Int) async throws -> (accepted: Bool, sources: [ImageSource]) {
        let collected = Collected()
        let accepted = DroppedImages.load(providers) { collected.sources.append($0) }
        for _ in 0..<100 where collected.sources.count < count {
            try await Task.sleep(for: .milliseconds(20))
        }
        return (accepted, collected.sources)
    }

    @MainActor
    final class Collected {
        var sources: [ImageSource] = []
    }

    @Test func ファイルはURLで渡す() async throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "feedbackkit-\(UUID().uuidString).jpg")
        try ImageTests.makeJPEGWithGPS(width: 64, height: 48).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        let result = try await Self.load([NSItemProvider(object: url as NSURL)], expecting: 1)
        #expect(result.accepted)
        guard case .url(let received)? = result.sources.first else {
            Issue.record("URL で渡されなかった：\(result.sources)")
            return
        }
        #expect(received.standardizedFileURL == url.standardizedFileURL)
    }

    @Test func 画像のデータはデータで渡す() async throws {
        let jpeg = try ImageTests.makeJPEGWithGPS(width: 64, height: 48)
        let provider = NSItemProvider()
        provider.registerDataRepresentation(forTypeIdentifier: UTType.jpeg.identifier, visibility: .all) { completion in
            completion(jpeg, nil)
            return nil
        }
        let result = try await Self.load([provider], expecting: 1)
        #expect(result.accepted)
        guard case .data(let received)? = result.sources.first else {
            Issue.record("データで渡されなかった：\(result.sources)")
            return
        }
        #expect(received == jpeg)
    }

    @Test func 画像でもファイルでもないものは受けない() async throws {
        let result = try await Self.load([NSItemProvider(object: "文字" as NSString)], expecting: 0)
        #expect(!result.accepted)
        #expect(result.sources.isEmpty)
    }

    @Test func ドロップした画像がフォームに付く() async throws {
        let model = FormModelTests.makeModel(transport: FakeTransport([]))
        let jpeg = try ImageTests.makeJPEGWithGPS(width: 64, height: 48)
        let provider = NSItemProvider()
        provider.registerDataRepresentation(forTypeIdentifier: UTType.jpeg.identifier, visibility: .all) { completion in
            completion(jpeg, nil)
            return nil
        }
        #expect(DroppedImages.load([provider]) { model.addImages(sources: [$0]) })
        for _ in 0..<100 where model.images.isEmpty {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(model.images.count == 1)
    }
}
