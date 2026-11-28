import Foundation
import Testing
@testable import FeedbackKit

/// 項目の確かめ（足りない・長すぎる）
struct ValidationTests {
    /// 不具合の要る項目をすべて書いた書きかけ
    static func filledBug() -> FeedbackDraft {
        var draft = FeedbackDraft()
        draft.kind = .bug
        draft.title = "ウインドウが閉じない"
        draft.steps = "見出しをダブルクリックした"
        draft.actual = "閉じなかった"
        draft.frequency = .always
        return draft
    }

    static func filledRequest() -> FeedbackDraft {
        var draft = FeedbackDraft()
        draft.kind = .request
        draft.title = "並べ替えたい"
        draft.want = "名前の順に並べ替えたい"
        return draft
    }

    @Test func 要る項目を書けば問題はない() {
        #expect(ReportBuilder.validate(Self.filledBug()).isEmpty)
        #expect(ReportBuilder.validate(Self.filledRequest()).isEmpty)
    }

    @Test func 最初は不具合のタブ() {
        #expect(FeedbackDraft().kind == .bug)
    }

    @Test func 不具合の要る項目が足りない() {
        let problems = ReportBuilder.validate(FeedbackDraft())
        #expect(problems == [
            .title: .missing,
            .steps: .missing,
            .actual: .missing,
            .frequency: .missing,
        ])
    }

    @Test func 改善の依頼の要る項目が足りない() {
        var draft = FeedbackDraft()
        draft.kind = .request
        #expect(ReportBuilder.validate(draft) == [.title: .missing, .want: .missing])
    }

    @Test func 空白と改行だけは書いていないのと同じ() {
        var draft = Self.filledBug()
        draft.title = "  \n\t "
        draft.actual = "\n\n"
        #expect(ReportBuilder.validate(draft) == [.title: .missing, .actual: .missing])
    }

    @Test func 題名は100文字まで() {
        var draft = Self.filledBug()
        draft.title = String(repeating: "あ", count: 100)
        #expect(ReportBuilder.validate(draft).isEmpty)
        draft.title = String(repeating: "あ", count: 101)
        #expect(ReportBuilder.validate(draft) == [.title: .tooLong(limit: 100)])
        // 前後の空白は数えない
        draft.title = "  " + String(repeating: "あ", count: 100) + "  "
        #expect(ReportBuilder.validate(draft).isEmpty)
    }

    @Test func 文の項目は5000文字まで() {
        var draft = Self.filledBug()
        draft.steps = String(repeating: "a", count: 5_000)
        #expect(ReportBuilder.validate(draft).isEmpty)
        draft.steps = String(repeating: "a", count: 5_001)
        draft.expected = String(repeating: "b", count: 5_001)
        #expect(ReportBuilder.validate(draft) == [
            .steps: .tooLong(limit: 5_000),
            .expected: .tooLong(limit: 5_000),
        ])

        var request = Self.filledRequest()
        request.benefit = String(repeating: "c", count: 5_001)
        #expect(ReportBuilder.validate(request) == [.benefit: .tooLong(limit: 5_000)])
    }

    @Test func いまのタブでない項目は確かめない() {
        // 改善の依頼のタブでは、不具合の項目が空でも長すぎても問題にしない
        var draft = Self.filledRequest()
        draft.steps = String(repeating: "a", count: 6_000)
        #expect(ReportBuilder.validate(draft).isEmpty)
    }

    @Test func 項目の決まり() {
        // 仕様の 3 の節の表のとおり
        #expect(FeedbackKind.bug.fields == [.steps, .actual, .expected, .frequency])
        #expect(FeedbackKind.request.fields == [.want, .benefit])
        #expect(FeedbackField.allCases.filter { !$0.isRequired } == [.expected, .benefit])
        #expect(FeedbackField.title.limit == 100)
        #expect(FeedbackField.frequency.limit == nil)
        #expect(FeedbackField.allCases.filter { $0.textKeyPath == nil } == [.frequency])
    }

    @Test func 送る値は前後の空白を消したもの() {
        var draft = FeedbackDraft()
        draft.steps = "  書いた \n"
        #expect(draft.value(for: .steps) == "書いた")
        #expect(draft.value(for: .frequency) == "")
        draft.frequency = .sometimes
        #expect(draft.value(for: .frequency) == "sometimes")
    }

    @Test func 文字数はコードポイントで数える() {
        #expect(FeedbackLimits.count("あいう") == 3)
        #expect(FeedbackLimits.count("👍") == 1)
        #expect(FeedbackLimits.prefix("あいうえお", 3) == "あいう")
        #expect(FeedbackLimits.prefix("あい", 3) == "あい")
    }
}
