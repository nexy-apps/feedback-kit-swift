// swift-tools-version: 6.2
import PackageDescription

// Pin シリーズのアプリの中に出す「不具合の報告・改善の依頼」のフォームの部品
let package = Package(
    name: "FeedbackKit",
    // 画面の言葉は日本語が元の言語で、英語の訳を翻訳表（Resources/Localizable.xcstrings）に書く
    defaultLocalization: "ja",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "FeedbackKit", targets: ["FeedbackKit"]),
    ],
    targets: [
        .target(name: "FeedbackKit", resources: [.process("Resources")]),
        .testTarget(name: "FeedbackKitTests", dependencies: ["FeedbackKit"]),
    ]
)
