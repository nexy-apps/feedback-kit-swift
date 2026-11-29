import Testing
@testable import FeedbackKit

/// テストを決めた言語で流す（テストを流すプログラムの言語によらず、同じ結果にするため）。
/// 付けた中の Task {} にも引き継がれる
struct LanguageTrait: SuiteTrait, TestTrait, TestScoping {
    let language: String

    var isRecursive: Bool { true }

    func provideScope(
        for test: Test,
        testCase: Test.Case?,
        performing function: @Sendable () async throws -> Void
    ) async throws {
        try await FormLanguage.$override.withValue(language) {
            try await function()
        }
    }
}

extension Trait where Self == LanguageTrait {
    /// 画面の言語を決めて流す（"ja" か "en"）
    static func language(_ language: String) -> Self {
        LanguageTrait(language: language)
    }
}
