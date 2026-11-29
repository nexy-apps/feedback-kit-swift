import Foundation
import Testing
@testable import FeedbackKit

/// 送る中身（report の JSON）の組み立て
struct PayloadTests {
    static let system = SystemInfo(version: "0.1.0", build: "1", osVersion: "26.1", macKind: "Apple Silicon")
    static let settings = [
        FeedbackSetting(name: "出し方：ドラッグを始めたら、画面の端に棚を出す", value: "オン"),
        FeedbackSetting(name: "出し方：ドラッグ中にマウスを振ったら、棚を出す", value: "オフ"),
    ]

    /// JSON を辞書に読み直す
    static func object(_ payload: ReportPayload) throws -> [String: Any] {
        let data = try payload.jsonData()
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test func 不具合のJSONの形() throws {
        var draft = ValidationTests.filledBug()
        draft.title = "  ウインドウが閉じない \n"
        draft.expected = "閉じてほしい"
        let context = ReportBuilder.context(system: Self.system, settings: Self.settings)
        let payload = ReportBuilder.payload(
            draft: draft, appID: "app.nexy.Pinshelf", context: context, clientID: "6f1c0000-0000-4000-8000-000000000000"
        )
        let json = try Self.object(payload)

        #expect(Set(json.keys) == ["schemaVersion", "app", "platform", "kind", "title", "fields", "context", "clientId"])
        #expect(json["schemaVersion"] as? Int == 1)
        // アプリの ID は大文字と小文字を変えずに送る
        #expect(json["app"] as? String == "app.nexy.Pinshelf")
        #expect(json["platform"] as? String == "macos")
        #expect(json["kind"] as? String == "bug")
        #expect(json["title"] as? String == "ウインドウが閉じない")
        #expect(json["clientId"] as? String == "6f1c0000-0000-4000-8000-000000000000")
        #expect(json["fields"] as? [String: String] == [
            "steps": "見出しをダブルクリックした",
            "actual": "閉じなかった",
            "expected": "閉じてほしい",
            "frequency": "always",
        ])
        let items = try #require(json["context"] as? [[String: String]])
        #expect(items == [
            ["name": "版", "value": "0.1.0（1）"],
            ["name": "macOS", "value": "26.1"],
            ["name": "Mac", "value": "Apple Silicon"],
            ["name": "出し方：ドラッグを始めたら、画面の端に棚を出す", "value": "オン"],
            ["name": "出し方：ドラッグ中にマウスを振ったら、棚を出す", "value": "オフ"],
        ])
        // メールの項目はない
        #expect(json["email"] == nil)
    }

    @Test func 書かなかった任意の項目は送らない() throws {
        var draft = ValidationTests.filledBug()
        draft.expected = "   "
        let fields = ReportBuilder.fields(for: draft)
        #expect(fields["expected"] == nil)
        #expect(Set(fields.keys) == ["steps", "actual", "frequency"])
    }

    @Test func 改善の依頼でも不具合と同じ自動の情報を付ける() throws {
        var draft = ValidationTests.filledRequest()
        // 不具合のタブの書きかけが残っていても、送るのは改善の依頼の項目だけ
        draft.steps = "不具合のタブで書いたもの"
        draft.frequency = .once
        draft.benefit = " 探す手間が減る "
        let context = ReportBuilder.context(system: Self.system, settings: Self.settings)
        let payload = ReportBuilder.payload(draft: draft, appID: "app.nexy.Pinshelf", context: context, clientID: "x")
        let json = try Self.object(payload)

        #expect(json["kind"] as? String == "request")
        #expect(json["fields"] as? [String: String] == ["want": "名前の順に並べ替えたい", "benefit": "探す手間が減る"])
        // 改善の依頼でも、版・macOS・Mac とアプリの設定を付ける
        #expect(json["context"] as? [[String: String]] == [
            ["name": "版", "value": "0.1.0（1）"],
            ["name": "macOS", "value": "26.1"],
            ["name": "Mac", "value": "Apple Silicon"],
            ["name": "出し方：ドラッグを始めたら、画面の端に棚を出す", "value": "オン"],
            ["name": "出し方：ドラッグ中にマウスを振ったら、棚を出す", "value": "オフ"],
        ])
    }

    @Test func 自動で付ける情報は上限で切る() {
        let many = (1...30).map { FeedbackSetting(name: "設定 \($0)", value: "オン") }
        let long = FeedbackSetting(name: String(repeating: "名", count: 80), value: String(repeating: "値", count: 300))
        let context = ReportBuilder.context(system: Self.system, settings: [long] + many)
        #expect(context.count == 20)
        #expect(FeedbackLimits.count(context[3].name) == 60)
        #expect(FeedbackLimits.count(context[3].value) == 200)
    }

    @Test func 版の書き方() {
        #expect(SystemInfo(version: "0.1.0", build: "12", osVersion: "", macKind: "").versionText == "0.1.0（12）")
        #expect(SystemInfo(version: "0.1.0", build: nil, osVersion: "", macKind: "").versionText == "0.1.0")
        #expect(SystemInfo(version: "1.0", build: "1.0", osVersion: "", macKind: "").versionText == "1.0")
        #expect(SystemInfo.osVersionText(OperatingSystemVersion(majorVersion: 26, minorVersion: 1, patchVersion: 0)) == "26.1")
        #expect(SystemInfo.osVersionText(OperatingSystemVersion(majorVersion: 14, minorVersion: 7, patchVersion: 2)) == "14.7.2")
    }

    @Test func いまのMacの情報を集められる() {
        let info = SystemInfo.current()
        #expect(!info.osVersion.isEmpty)
        #expect(["Apple Silicon", "Intel"].contains(info.macKind))
    }
}
