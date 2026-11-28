import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// 添付する画像の元（ファイルか、貼り付け・ドラッグで来たデータ）
enum ImageSource: Sendable {
    case url(URL)
    case data(Data)
}

/// 画像を縮めて、付加情報のない JPEG にする（仕様の 7・12 の節）
enum ImageProcessor {
    enum Failure: Error, Equatable {
        /// 画像として読めない
        case unreadable
        /// 小さくしても 1 MiB に収まらない（まずない）
        case tooLarge
    }

    /// 試す JPEG の質。上から順に試し、1 MiB に収まったところで止める
    static let qualities: [Double] = [0.85, 0.75, 0.65, 0.55, 0.45]

    /// 元から JPEG を作る。重いので、画面の動きとは別のところで行う
    static func process(_ source: ImageSource) async -> Result<Data, Failure> {
        await Task.detached(priority: .userInitiated) {
            do {
                switch source {
                case .url(let url):
                    // ファイルを選ぶ画面で選んだファイルは、読む間だけ許可を得る
                    let accessing = url.startAccessingSecurityScopedResource()
                    defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                    return .success(try makeJPEG(from: url))
                case .data(let data):
                    return .success(try makeJPEG(from: data))
                }
            } catch let failure as Failure {
                return .failure(failure)
            } catch {
                return .failure(.unreadable)
            }
        }.value
    }

    static func makeJPEG(from data: Data) throws -> Data {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { throw Failure.unreadable }
        return try makeJPEG(from: source)
    }

    static func makeJPEG(from url: URL) throws -> Data {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { throw Failure.unreadable }
        return try makeJPEG(from: source)
    }

    static func makeJPEG(
        from source: CGImageSource,
        maxPixel: Int = FeedbackLimits.imagePixelMax,
        maxBytes: Int = FeedbackLimits.imageBytesMax
    ) throws -> Data {
        guard CGImageSourceGetCount(source) > 0 else { throw Failure.unreadable }
        // 長い辺を maxPixel 以下にし、写真の向き（Orientation）を絵に反映させて読む。
        // 読んだ絵には付加情報が付いていない
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            throw Failure.unreadable
        }

        var width = thumbnail.width
        var height = thumbnail.height
        while true {
            // sRGB の白い下地に描き直す（透明な部分を白にし、色の扱いをそろえる）
            guard let flat = flatten(thumbnail, width: width, height: height) else { throw Failure.unreadable }
            for quality in qualities {
                if let jpeg = encodeJPEG(flat, quality: quality), jpeg.count <= maxBytes {
                    return jpeg
                }
            }
            // 質を下げても収まらなければ、大きさを 8 割にしてやり直す
            width = Int(Double(width) * 0.8)
            height = Int(Double(height) * 0.8)
            if min(width, height) < 16 { throw Failure.tooLarge }
        }
    }

    /// sRGB・8 ビット・白い下地の絵に描き直す
    static func flatten(_ image: CGImage, width: Int, height: Int) -> CGImage? {
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil,
                  width: width,
                  height: height,
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: colorSpace,
                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
              )
        else { return nil }
        let rect = CGRect(x: 0, y: 0, width: width, height: height)
        context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
        context.fill(rect)
        context.interpolationQuality = .high
        context.draw(image, in: rect)
        return context.makeImage()
    }

    /// JPEG に書き出す。付ける設定は質だけで、位置情報などの付加情報は付けない。
    /// 書き出す仕組みが自分で足す付加情報の部分も取り除く
    static func encodeJPEG(_ image: CGImage, quality: Double) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            data as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil
        ) else { return nil }
        let properties: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: quality,
        ]
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return stripMetadata(data as Data)
    }

    /// JPEG の付加情報の部分（APP1〜APP15：Exif・XMP など、と COM：コメント）を取り除く。
    /// APP0（JFIF）と、絵の本体に要る部分は残す。形が読めないときは nil
    static func stripMetadata(_ jpeg: Data) -> Data? {
        let bytes = [UInt8](jpeg)
        guard bytes.count > 4, bytes[0] == 0xFF, bytes[1] == 0xD8 else { return nil }
        var output: [UInt8] = [0xFF, 0xD8]
        output.reserveCapacity(bytes.count)
        var index = 2
        while index + 4 <= bytes.count {
            guard bytes[index] == 0xFF else { return nil }
            let marker = bytes[index + 1]
            if marker == 0xDA {
                // ここから先は絵の本体なので、そのまま写す
                output.append(contentsOf: bytes[index...])
                return Data(output)
            }
            let length = Int(bytes[index + 2]) << 8 | Int(bytes[index + 3])
            let end = index + 2 + length
            guard length >= 2, end <= bytes.count else { return nil }
            let isMetadata = (0xE1...0xEF).contains(marker) || marker == 0xFE
            if !isMetadata { output.append(contentsOf: bytes[index..<end]) }
            index = end
        }
        return nil
    }
}
