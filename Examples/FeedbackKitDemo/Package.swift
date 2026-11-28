// swift-tools-version: 6.2
import PackageDescription

// 部品を手元で動かして見るための見本のアプリ（部品の利用者には読み込まれない）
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
