// swift-tools-version: 6.2
import PackageDescription

// Pin シリーズのアプリの中に出す「不具合の報告・改善の依頼」のフォームの部品
let package = Package(
    name: "FeedbackKit",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "FeedbackKit", targets: ["FeedbackKit"]),
    ],
    targets: [
        .target(name: "FeedbackKit"),
        .testTarget(name: "FeedbackKitTests", dependencies: ["FeedbackKit"]),
    ]
)
