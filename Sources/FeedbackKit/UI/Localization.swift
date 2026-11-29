import Foundation

/// 画面の言葉の言語（Pin シリーズの決まり 16 の節）。
///
/// 部品は言語の設定を持たず、アプリがいま使っている言語（`Bundle.main.preferredLocalizations` の先頭）に合わせる。
/// 部品の翻訳表（`Bundle.module`）にふつうに任せると、Mac の言語の設定と部品の言語（日本語・英語）から選ばれるため、
/// 英語に対応していないアプリでも、Mac が英語ならフォームだけが英語になってしまう。そうならないよう、アプリの言語を見て選ぶ
enum FormLanguage {
    /// 部品が言葉を持っている言語。日本語は元の言語（翻訳表のキーそのもの）
    static let supported = ["ja", "en"]

    /// テストで言語を決めて流すときに使う（ふだんは nil で、アプリの言語に合わせる）
    @TaskLocal static var override: String?

    /// いまの画面の言語（「ja」か「en」）
    static var current: String {
        override ?? resolve(appLanguage: Bundle.main.preferredLocalizations.first)
    }

    /// アプリの言語から、部品の言語を決める。
    /// 日本語・英語はそのまま。部品が言葉を持っていない言語のアプリでは英語にする（日本語より読める人が多いため）。
    /// アプリの言語が分からないときは、元の言語の日本語にする
    static func resolve(appLanguage: String?) -> String {
        guard let appLanguage, !appLanguage.isEmpty else { return "ja" }
        let code = Locale(identifier: appLanguage).language.languageCode?.identifier ?? appLanguage
        return supported.contains(code) ? code : "en"
    }
}

/// 画面の言葉を、いまの画面の言語で部品の翻訳表から引く。
/// 差し込む数（`\(count)`）は、翻訳表の複数形の書き分けで英語の単数・複数を分ける
func localized(_ key: String.LocalizationValue) -> String {
    let resource = LocalizedStringResource(
        key,
        locale: Locale(identifier: FormLanguage.current),
        bundle: .atURL(Bundle.module.bundleURL)
    )
    return String(localized: resource)
}
