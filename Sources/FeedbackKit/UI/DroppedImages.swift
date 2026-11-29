import Foundation
import UniformTypeIdentifiers

/// ドロップされたものから、添付する画像を取り出す（貼り付けの PasteboardImages と対になる）
enum DroppedImages {
    /// 受けられるものがあれば true を返し、読めたものから順に deliver に渡す。
    /// ファイルは URL で、画像のデータ（ほかのアプリから絵だけをドラッグしたときなど）はデータで渡す
    @discardableResult
    static func load(
        _ providers: [NSItemProvider],
        deliver: @escaping @MainActor @Sendable (ImageSource) -> Void
    ) -> Bool {
        var accepted = false
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                accepted = true
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { return }
                    Task { @MainActor in deliver(.url(url)) }
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                accepted = true
                provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                    guard let data else { return }
                    Task { @MainActor in deliver(.data(data)) }
                }
            }
        }
        return accepted
    }
}
