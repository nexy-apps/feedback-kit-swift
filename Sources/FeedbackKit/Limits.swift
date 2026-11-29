import Foundation

/// 文字数の上限など（仕様の 3 の節）
enum FeedbackLimits {
    static let titleMax = 100
    static let textMax = 5_000
    static let contextCountMax = 20
    static let contextNameMax = 60
    static let contextValueMax = 200
    static let imageCountMax = 3
    /// 画像 1 枚の上限（1 MiB）
    static let imageBytesMax = 1_048_576
    /// 画像の長い辺
    static let imagePixelMax = 2_000

    /// 文字数の数え方。Unicode のコードポイントの数で数える
    /// （中継と数え方をそろえるため 1 か所にまとめる。仕様のノートの 15 の節で確かめ中）
    static func count(_ text: String) -> Int {
        text.unicodeScalars.count
    }

    /// 上限の文字数で切る
    static func prefix(_ text: String, _ max: Int) -> String {
        guard count(text) > max else { return text }
        var scalars = String.UnicodeScalarView()
        scalars.append(contentsOf: text.unicodeScalars.prefix(max))
        return String(scalars)
    }
}
