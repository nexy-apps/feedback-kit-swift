import AppKit
import SwiftUI
import Testing
@testable import FeedbackKit

/// 画面を PNG に描き出して、見た目を目で確かめるためのもの。
/// FEEDBACK_KIT_SNAPSHOT_DIR に書き出す先のフォルダを入れたときだけ動く
@MainActor
@Suite(.enabled(if: ProcessInfo.processInfo.environment["FEEDBACK_KIT_SNAPSHOT_DIR"] != nil), .language("ja"))
struct SnapshotTests {
    static var directory: URL {
        URL(fileURLWithPath: ProcessInfo.processInfo.environment["FEEDBACK_KIT_SNAPSHOT_DIR"] ?? NSTemporaryDirectory())
    }

    func render(_ model: FeedbackFormModel, name: String, size: NSSize = NSSize(width: 560, height: 900)) throws {
        let view = NSHostingView(rootView: FeedbackFormView(model: model) {})
        view.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        let rep = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: rep)
        let png = try #require(rep.representation(using: .png, properties: [:]))
        try png.write(to: Self.directory.appending(path: "\(name).png"))
    }

    /// 日本語と英語の両方で描き出す（英語の文がはみ出していないかを見るため）
    @Test(arguments: ["ja", "en"])
    func 描き出す(language: String) async throws {
        try await FormLanguage.$override.withValue(language) {
            try await renderAll(prefix: language)
        }
    }

    func renderAll(prefix: String) async throws {
        let model = FormModelTests.makeModel(transport: FakeTransport([
            .http(status: 429, body: ResponseTests.errorJSON("rate_limited"), headers: ["Retry-After": "300"]),
        ]))
        try render(model, name: "\(prefix)-1-bug-empty")

        model.draft = ValidationTests.filledBug()
        model.draft.title = ""
        model.draft.actual = ""
        await model.send()
        try render(model, name: "\(prefix)-2-bug-problems")

        model.draft = ValidationTests.filledBug()
        model.addImages(data: [
            try ImageTests.makeJPEGWithGPS(width: 640, height: 400),
            try ImageTests.makeJPEGWithGPS(width: 300, height: 500),
        ])
        try await FormModelTests.waitForImages(model)
        await model.send()
        try render(model, name: "\(prefix)-3-bug-rate-limited")

        let request = FormModelTests.makeModel(transport: FakeTransport([]))
        request.draft = ValidationTests.filledBug()
        request.draft.kind = .request
        request.draft.want = "名前の順に並べ替えたい"
        request.addImages(data: [
            try ImageTests.makeJPEGWithGPS(width: 640, height: 400),
            try ImageTests.makeJPEGWithGPS(width: 300, height: 500),
        ])
        try await FormModelTests.waitForImages(request)
        try render(request, name: "\(prefix)-4-request")

        request.isContextExpanded = true
        try render(request, name: "\(prefix)-4b-request-context-open")

        let accepted = FormModelTests.makeModel(transport: FakeTransport([
            .http(status: 201, body: FakeTransport.acceptedBody, headers: [:]),
        ]))
        accepted.draft = ValidationTests.filledRequest()
        await accepted.send()
        try render(accepted, name: "\(prefix)-5-accepted", size: NSSize(width: 560, height: 400))
    }
}
