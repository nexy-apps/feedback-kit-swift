import AppKit
import Foundation
import Testing
@testable import FeedbackKit

/// フォームの送る動き（送れたら消す・失敗したら残す・送っている間は押せない）
@MainActor
@Suite(.language("ja"))
struct FormModelTests {
    static func makeModel(transport: FakeTransport, defaults: UserDefaults = ClientIDStoreTests.makeDefaults()) -> FeedbackFormModel {
        FeedbackFormModel(
            configuration: FeedbackConfiguration(
                appID: "app.nexy.Pinshelf",
                appName: "Pinshelf",
                endpoint: URL(string: "https://feedback.example.workers.dev")!,
                settings: PayloadTests.settings
            ),
            client: FeedbackClient(transport: transport),
            clientIDStore: ClientIDStore(defaults: defaults),
            systemInfo: PayloadTests.system
        )
    }

    /// 画像を縮め終わるのを待つ（4 秒まで）
    static func waitForImages(_ model: FeedbackFormModel) async throws {
        for _ in 0..<200 where model.processingCount > 0 {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(model.processingCount == 0, "画像を縮め終わらなかった")
    }

    @Test func 送れたら受け付けましたにして書きかけを消す() async throws {
        let transport = FakeTransport([.http(status: 201, body: FakeTransport.acceptedBody, headers: [:])])
        let model = Self.makeModel(transport: transport)
        model.draft = ValidationTests.filledBug()

        await model.send()

        #expect(model.accepted?.issueUrl == URL(string: "https://github.com/nexy-apps/pinshelf/issues/12"))
        #expect(model.draft == FeedbackDraft())
        #expect(model.images.isEmpty)
        #expect(model.errorMessage == nil)

        model.startOver()
        #expect(model.accepted == nil)
    }

    @Test func 失敗したら書きかけを残してcodeごとに知らせる() async throws {
        let transport = FakeTransport([.http(status: 429, body: ResponseTests.errorJSON("rate_limited"), headers: [:])])
        let model = Self.makeModel(transport: transport)
        let draft = ValidationTests.filledBug()
        model.draft = draft

        await model.send()

        #expect(model.accepted == nil)
        #expect(model.draft == draft)
        #expect(model.errorMessage?.contains("しばらくしてから送ってください") == true)
        #expect(model.canSend)
    }

    @Test func 項目が足りなければ送らない() async {
        let transport = FakeTransport([])
        let model = Self.makeModel(transport: transport)
        model.draft.title = "題名だけ"

        await model.send()

        #expect(transport.requests.isEmpty)
        #expect(model.problems[.steps] == .missing)
        #expect(model.problems[.title] == nil)
        #expect(model.errorMessage != nil)

        // 直したら、その項目の知らせは消える
        model.draft.steps = "書いた"
        model.clearProblemIfFixed()
        #expect(model.problems[.steps] == nil)
        #expect(model.problems[.actual] == .missing)
    }

    @Test func 送っている間は送るを押せない() async {
        let holder = ModelHolder()
        let transport = FakeTransport([.http(status: 201, body: FakeTransport.acceptedBody, headers: [:])]) {
            await MainActor.run {
                #expect(holder.model?.isSending == true)
                #expect(holder.model?.canSend == false)
                // 送っている間は画像を足せない（送れたときに一緒に消えてしまうため）
                #expect(holder.model?.canAddImages == false)
                holder.model?.addImages(data: [Data([0xFF, 0xD8, 0xFF])])
                #expect(holder.model?.processingCount == 0)
            }
        }
        let model = Self.makeModel(transport: transport)
        holder.model = model
        model.draft = ValidationTests.filledRequest()

        await model.send()
        #expect(model.isSending == false)
        #expect(transport.requests.count == 1)
    }

    @Test func 同じclientIdを送り続ける() async throws {
        let defaults = ClientIDStoreTests.makeDefaults()
        let transport = FakeTransport([
            .http(status: 502, body: ResponseTests.errorJSON("upstream_failed"), headers: [:]),
            .http(status: 201, body: FakeTransport.acceptedBody, headers: [:]),
        ])
        let model = Self.makeModel(transport: transport, defaults: defaults)
        model.draft = ValidationTests.filledBug()
        await model.send()
        await model.send()

        let ids = try transport.requests.map { request -> String in
            let report = try parseMultipart(request: request)[0].body
            let json = try #require(try JSONSerialization.jsonObject(with: report) as? [String: Any])
            return try #require(json["clientId"] as? String)
        }
        #expect(ids.count == 2)
        #expect(ids[0] == ids[1])
        #expect(ids[0] == defaults.string(forKey: ClientIDStore.key))
    }

    @Test func 中継の理由を項目の問題にする() {
        #expect(FeedbackFormModel.problem(for: .title, code: "too_long") == .tooLong(limit: 100))
        #expect(FeedbackFormModel.problem(for: .steps, code: "too_long") == .tooLong(limit: 5_000))
        #expect(FeedbackFormModel.problem(for: .frequency, code: "too_long") == .missing)
        #expect(FeedbackFormModel.problem(for: .want, code: "missing") == .missing)
    }

    @Test func 閉じて開き直すと知らせは消え書きかけは残る() async throws {
        let model = Self.makeModel(transport: FakeTransport([
            .http(status: 429, body: ResponseTests.errorJSON("rate_limited"), headers: [:]),
        ]))

        // 足りない項目の知らせ（赤い字）
        model.draft.title = "題名だけ"
        await model.send()
        #expect(!model.problems.isEmpty)
        #expect(model.errorMessage == FormText.fixProblems)
        // 画像の知らせ
        model.addImages(data: [Data("not an image".utf8)])
        try await Self.waitForImages(model)
        #expect(model.imageMessage == FormText.unreadableImage)

        model.windowDidClose()
        #expect(model.problems.isEmpty)
        #expect(model.errorMessage == nil)
        #expect(model.imageMessage == nil)
        #expect(model.draft.title == "題名だけ")

        // 送れなかったときの知らせも消える。書きかけと画像は残る
        model.draft = ValidationTests.filledBug()
        model.addImages(data: [try ImageTests.makeJPEGWithGPS(width: 64, height: 48)])
        try await Self.waitForImages(model)
        await model.send()
        #expect(model.errorMessage?.contains("しばらくしてから送ってください") == true)
        model.windowDidClose()
        #expect(model.errorMessage == nil)
        #expect(model.draft == ValidationTests.filledBug())
        #expect(model.images.count == 1)

        // 開き直したあと、足りない項目があれば次の「送る」でまた出る
        model.draft.actual = ""
        await model.send()
        #expect(model.problems[.actual] == .missing)
    }

    @Test func 一緒に送る情報は閉じた状態から始まる() async {
        let model = Self.makeModel(transport: FakeTransport([.http(status: 201, body: FakeTransport.acceptedBody, headers: [:])]))
        #expect(!model.isContextExpanded)

        // 開いてからウインドウを閉じると、次は閉じた状態から始まる。書きかけは残す
        model.isContextExpanded = true
        model.draft.title = "書きかけ"
        model.windowDidClose()
        #expect(!model.isContextExpanded)
        #expect(model.draft.title == "書きかけ")

        // 受け付けたあとに閉じたら、新しいフォームから始まる
        model.draft = ValidationTests.filledBug()
        await model.send()
        #expect(model.accepted != nil)
        model.isContextExpanded = true
        model.windowDidClose()
        #expect(model.accepted == nil)
        #expect(!model.isContextExpanded)
    }

    @Test func どちらのタブでも同じ自動の情報を見せる() {
        let model = Self.makeModel(transport: FakeTransport([]))
        let bug = model.contextItems
        #expect(bug.count == 5)
        #expect(bug.map(\.name).prefix(3) == ["版", "macOS", "Mac"])
        model.draft.kind = .request
        // 改善の依頼でも、アプリの設定まで同じものを見せる
        #expect(model.contextItems == bug)
    }

    @Test func 改善の依頼でも設定を付けて送る() async throws {
        let transport = FakeTransport([.http(status: 201, body: FakeTransport.acceptedBody, headers: [:])])
        let model = Self.makeModel(transport: transport)
        model.draft = ValidationTests.filledRequest()
        await model.send()

        let report = try parseMultipart(request: try #require(transport.requests.first))[0].body
        let json = try #require(try JSONSerialization.jsonObject(with: report) as? [String: Any])
        let names = try #require(json["context"] as? [[String: String]]).compactMap { $0["name"] }
        #expect(json["kind"] as? String == "request")
        #expect(names == ["版", "macOS", "Mac"] + PayloadTests.settings.map(\.name))
    }

    @Test func 画像は3枚までで外せる() async throws {
        let model = Self.makeModel(transport: FakeTransport([]))
        let data = try ImageTests.makeJPEGWithGPS(width: 64, height: 48)
        model.addImages(data: [data, data, data, data])
        #expect(model.imageMessage == FormText.tooManyImages)
        #expect(model.processingCount == 3)
        #expect(!model.canAddImages)

        try await Self.waitForImages(model)
        #expect(model.images.count == 3)

        model.removeImage(model.images[0].id)
        #expect(model.images.count == 2)
        #expect(model.canAddImages)
    }

    @Test func 読めないものは知らせる() async throws {
        let model = Self.makeModel(transport: FakeTransport([]))
        model.addImages(data: [Data("not an image".utf8)])
        try await Self.waitForImages(model)
        #expect(model.images.isEmpty)
        #expect(model.imageMessage == FormText.unreadableImage)
    }
}

/// 偽物の通信の中から、モデルを見るための入れ物
@MainActor
final class ModelHolder {
    var model: FeedbackFormModel?
}

/// ⌘V の貼り付けで画像を添付するかの判断
@MainActor
struct PasteTests {
    static func makePasteboard() -> NSPasteboard {
        let pasteboard = NSPasteboard(name: NSPasteboard.Name("FeedbackKitTests-\(UUID().uuidString)"))
        pasteboard.clearContents()
        return pasteboard
    }

    @Test func 画像のデータだけなら添付する() throws {
        let model = FormModelTests.makeModel(transport: FakeTransport([]))
        let pasteboard = Self.makePasteboard()
        pasteboard.setData(try ImageTests.makeJPEGWithGPS(width: 64, height: 48), forType: NSPasteboard.PasteboardType("public.jpeg"))
        #expect(model.pasteImages(from: pasteboard))
        #expect(model.processingCount == 1)
    }

    @Test func 文字があれば文字の貼り付けにする() throws {
        let model = FormModelTests.makeModel(transport: FakeTransport([]))
        let pasteboard = Self.makePasteboard()
        pasteboard.declareTypes([.string, .png], owner: nil)
        pasteboard.setString("書いた文", forType: .string)
        pasteboard.setData(Data([0x89, 0x50]), forType: .png)
        #expect(!model.pasteImages(from: pasteboard))
        #expect(model.processingCount == 0)
    }

    @Test func 画像のファイルなら添付する() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "feedbackkit-\(UUID().uuidString).jpg")
        try ImageTests.makeJPEGWithGPS(width: 64, height: 48).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        let model = FormModelTests.makeModel(transport: FakeTransport([]))
        let pasteboard = Self.makePasteboard()
        // ファイルをコピーしたときは、ファイルの名前の文字も一緒に入る
        pasteboard.writeObjects([url as NSURL, url.lastPathComponent as NSString])
        #expect(model.pasteImages(from: pasteboard))
        #expect(model.processingCount == 1)
    }

    @Test func 画像でないファイルは添付しない() throws {
        let model = FormModelTests.makeModel(transport: FakeTransport([]))
        let pasteboard = Self.makePasteboard()
        pasteboard.writeObjects([URL(fileURLWithPath: "/tmp/memo.txt") as NSURL])
        #expect(!model.pasteImages(from: pasteboard))
    }
}
