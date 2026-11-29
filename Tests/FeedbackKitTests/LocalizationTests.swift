import AppKit
import Foundation
import Testing
@testable import FeedbackKit

/// 画面の言葉の多言語対応（Pin シリーズの決まり 16 の節）
struct LocalizationTests {
    // MARK: 言語の決め方

    @Test(arguments: [
        ("ja", "ja"), ("ja-JP", "ja"), ("en", "en"), ("en-GB", "en"), ("en_US", "en"),
        // 部品が言葉を持っていない言語のアプリでは英語
        ("fr", "en"), ("zh-Hans", "en"),
    ])
    func アプリの言語に合わせる(appLanguage: String, expected: String) {
        #expect(FormLanguage.resolve(appLanguage: appLanguage) == expected)
    }

    @Test func アプリの言語が分からなければ日本語() {
        #expect(FormLanguage.resolve(appLanguage: nil) == "ja")
        #expect(FormLanguage.resolve(appLanguage: "") == "ja")
    }

    @Test func 日本語だけのアプリでは日本語で出る() throws {
        // 英語に対応していないアプリ（翻訳が日本語だけ）の言語は、Mac が英語でも日本語になる
        let preferred = Bundle.preferredLocalizations(from: ["ja"], forPreferences: ["en-US", "fr"])
        #expect(FormLanguage.resolve(appLanguage: preferred.first) == "ja")
        // 日本語と英語のアプリでは、Mac が英語なら英語
        let both = Bundle.preferredLocalizations(from: ["ja", "en"], forPreferences: ["en-US", "ja"])
        #expect(FormLanguage.resolve(appLanguage: both.first) == "en")
    }

    // MARK: 訳

    @Test(.language("en")) func 英語の言葉() {
        #expect(FormText.send == "Send")
        #expect(FormText.close == "Close")
        #expect(FormText.required == "Required")
        #expect(FormText.optional == "Optional")
        #expect(FormText.chooseFile == "Choose File…")
        #expect(FormText.windowTitle(appName: "Demo") == "Report a Bug or Request a Feature — Demo")
        #expect(FeedbackKind.bug.label == "Bug")
        #expect(FeedbackKind.request.label == "Feature Request")
        #expect(Frequency.always.label == "Every Time")
        #expect(FeedbackField.steps.label == "What Did You Do?")
    }

    @Test(.language("ja")) func 日本語の言葉はキーのまま() {
        #expect(FormText.send == "送る")
        #expect(FormText.windowTitle(appName: "見本") == "不具合の報告・改善の依頼 — 見本")
        #expect(FeedbackKind.request.label == "改善の依頼")
        #expect(FieldProblem.tooLong(limit: 100).message == "100 文字までにしてください")
        #expect(FormText.imageNote == "任意・3 枚まで・公開されません")
        #expect(FormText.contextTitle(count: 5) == "一緒に送る情報（5 件）")
    }

    @Test(.language("en")) func 英語は単数と複数を分ける() {
        #expect(SubmissionFailure.waitText(seconds: 1) == "1 second")
        #expect(SubmissionFailure.waitText(seconds: 30) == "30 seconds")
        #expect(SubmissionFailure.waitText(seconds: 60) == "1 minute")
        #expect(SubmissionFailure.waitText(seconds: 61) == "2 minutes")
        #expect(SubmissionFailure.waitText(seconds: 3_600) == "1 hour")
        #expect(SubmissionFailure.waitText(seconds: 7_200) == "2 hours")
        #expect(FieldProblem.tooLong(limit: 1).message == "Use up to 1 character")
        #expect(FieldProblem.tooLong(limit: 100).message == "Use up to 100 characters")
        #expect(FormText.contextTitle(count: 1) == "Included Information (1 item)")
        #expect(FormText.contextTitle(count: 5) == "Included Information (5 items)")
        #expect(FormText.tooManyImages == "You can attach up to 3 images.")
        #expect(FormText.imageNote == "Optional · Up to 3 images · Not made public")
    }

    @Test(.language("en")) func 英語の知らせは文ごと訳す() {
        let invalid = SubmissionFailure.invalidRequest(fields: ["title": "too_long", "steps": "missing"]).message
        #expect(invalid == "There’s a problem with “What Did You Do?”, “Title”. Fix it, then send again.")
        let limited = SubmissionFailure.rateLimited(retryAfter: 120).message
        #expect(limited == "Too many reports were sent in a row. Wait a while, then send again (about 2 minutes).")
        #expect(SubmissionFailure.unexpected(status: 500, code: "x").message == "Couldn’t send your report (500 · x). Wait a moment, then try again.")
        #expect(SubmissionFailure.unexpected(status: 404, code: nil).message.contains("(404)"))
    }

    /// 画面に出る言葉を、できるだけ多く集める
    static func allScreenTexts() -> [String] {
        var texts = [
            FormText.windowTitle(appName: "X"), FormText.kindPicker, FormText.titlePlaceholder, FormText.titleNote,
            FormText.required, FormText.optional, FormText.imageTitle, FormText.imageNote, FormText.imageDropHint,
            FormText.chooseFile, FormText.removeImage, FormText.unreadableImage, FormText.tooManyImages,
            FormText.contextTitle(count: 2), FormText.contextDescription, FormText.contextExpanded,
            FormText.contextCollapsed, FormText.contextHint, FormText.publicNotice, FormText.send, FormText.sendHelp,
            FormText.sending, FormText.fixProblems, FormText.accepted, FormText.issueNotice, FormText.viewProgress,
            FormText.writeAnother, FormText.close,
            FieldProblem.missing.message, FieldProblem.tooLong(limit: 5_000).message,
            SubmissionFailure.fieldName("context"), SubmissionFailure.fieldName("image"),
        ]
        texts += FeedbackKind.allCases.map(\.label)
        texts += FeedbackField.allCases.map(\.label)
        texts += Frequency.allCases.map(\.label)
        let failures: [SubmissionFailure] = [
            .invalidRequest(fields: [:]), .invalidRequest(fields: ["title": "missing"]), .unknownApp, .tooLarge,
            .unsupportedImage, .rateLimited(retryAfter: nil), .rateLimited(retryAfter: 30), .upstreamFailed,
            .unexpected(status: 500, code: "x"), .timedOut, .offline, .cannotReach, .network(code: -1),
        ]
        texts += failures.map(\.message)
        return texts
    }

    @Test func 英語の画面に日本語が残らない() {
        let english = FormLanguage.$override.withValue("en") { Self.allScreenTexts() }
        for text in english {
            // ひらがな・カタカナ・漢字が入っていれば、訳が抜けている
            #expect(text.range(of: "[ぁ-んァ-ヶ一-龠「」（）、。]", options: .regularExpression) == nil, "\(text)")
        }
    }

    @Test func 翻訳表のすべての言葉に英語の訳がある() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Sources/FeedbackKit/Resources/Localizable.xcstrings")
        let catalog = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        #expect(catalog["sourceLanguage"] as? String == "ja")
        let strings = try #require(catalog["strings"] as? [String: [String: Any]])
        #expect(!strings.isEmpty)
        for (key, entry) in strings {
            let english = (entry["localizations"] as? [String: Any])?["en"] as? [String: Any]
            #expect(english?["stringUnit"] != nil || english?["variations"] != nil, "英語の訳がない：\(key)")
        }
    }

    // MARK: 送る中身は日本語のまま

    @Test func 英語の画面でも送る中身は変わらない() throws {
        // 同じ書きかけ・同じ設定・同じ clientId から、日本語と英語の画面で送る中身を作って比べる
        let japanese = try FormLanguage.$override.withValue("ja") { try Self.payload().jsonData() }
        let english = try FormLanguage.$override.withValue("en") { try Self.payload().jsonData() }
        #expect(japanese == english)

        let json = try #require(try JSONSerialization.jsonObject(with: english) as? [String: Any])
        let names = try #require(json["context"] as? [[String: String]]).compactMap { $0["name"] }
        // 自動で付ける情報の名前と、アプリから渡された設定は日本語のまま
        #expect(names == ["版", "macOS", "Mac"] + PayloadTests.settings.map(\.name))
        #expect(json["kind"] as? String == "bug")
        #expect((json["fields"] as? [String: String])?["frequency"] == "always")
    }

    @Test func 英語の画面でもフォームから送る中身は変わらない() async throws {
        func send(language: String) async throws -> Data {
            try await FormLanguage.$override.withValue(language) {
                let transport = FakeTransport([.http(status: 201, body: FakeTransport.acceptedBody, headers: [:])])
                let defaults = ClientIDStoreTests.makeDefaults()
                defaults.set("6f1c0000-0000-4000-8000-000000000000", forKey: ClientIDStore.key)
                let model = await FormModelTests.makeModel(transport: transport, defaults: defaults)
                await MainActor.run { model.draft = ValidationTests.filledRequest() }
                await model.send()
                return try parseMultipart(request: try #require(transport.requests.first))[0].body
            }
        }
        let japanese = try await send(language: "ja")
        let english = try await send(language: "en")
        #expect(japanese == english)
        #expect(String(decoding: english, as: UTF8.self).contains("\"name\":\"版\""))
    }

    /// 送る中身（report の JSON）を作る
    static func payload() -> ReportPayload {
        var draft = ValidationTests.filledBug()
        draft.expected = "閉じてほしい"
        return ReportBuilder.payload(
            draft: draft,
            appID: "app.nexy.Pinshelf",
            context: ReportBuilder.context(system: PayloadTests.system, settings: PayloadTests.settings),
            clientID: "6f1c0000-0000-4000-8000-000000000000"
        )
    }
}
