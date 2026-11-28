import AppKit
import UniformTypeIdentifiers

/// 貼り付けの中身から、添付する画像を取り出す
enum PasteboardImages {
    /// 画像のデータとして読む形（先にあるものから使う）
    static let imageTypes: [NSPasteboard.PasteboardType] = [
        .png,
        .tiff,
        NSPasteboard.PasteboardType(UTType.jpeg.identifier),
        NSPasteboard.PasteboardType(UTType.heic.identifier),
    ]

    /// 画像として添付するものを返す。なければ nil（ふつうの文字の貼り付けにする）。
    /// 画像のファイルか、文字を含まない画像のデータのときだけ画像として扱う
    /// （文字と画像の両方があるときは、文字の貼り付けにする）
    static func sources(in pasteboard: NSPasteboard) -> [ImageSource]? {
        let urls = imageFileURLs(in: pasteboard)
        if !urls.isEmpty { return urls.map { .url($0) } }

        let types = pasteboard.types ?? []
        guard !types.contains(.string),
              let type = imageTypes.first(where: types.contains),
              let data = pasteboard.data(forType: type)
        else { return nil }
        return [.data(data)]
    }

    /// 貼り付けの中身から、画像のファイルの URL を取り出す
    static func imageFileURLs(in pasteboard: NSPasteboard) -> [URL] {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL] ?? []
        return urls.filter(isImageFile)
    }

    static func isImageFile(_ url: URL) -> Bool {
        guard let type = UTType(filenameExtension: url.pathExtension) else { return false }
        return type.conforms(to: .image)
    }
}
