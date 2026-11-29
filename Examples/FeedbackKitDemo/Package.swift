// swift-tools-version: 6.2
import PackageDescription

// 部品を手元で動かして見るための見本のアプリ（部品の利用者には読み込まれない）。
// 日本語と英語の画面を確かめるときは、run-app.sh で .app の形にして開く
let package = Package(
    name: "FeedbackKitDemo",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(path: "../.."),
    ],
    targets: [
        .executableTarget(
            name: "FeedbackKitDemo",
            dependencies: [.product(name: "FeedbackKit", package: "feedback-kit-swift")]
        ),
    ]
)
