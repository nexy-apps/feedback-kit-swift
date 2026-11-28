import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import FeedbackKit

/// 画像：縮めたあと 1 MiB 以下になること、付加情報（特に位置情報）が残らないこと
struct ImageTests {
    /// でたらめな色の点で埋めた絵（縮めにくい絵）を作る
    static func makeNoiseImage(width: Int, height: Int, alpha: Bool = false) throws -> CGImage {
        let bytesPerRow = width * 4
        var pixels = [UInt8](repeating: 0, count: bytesPerRow * height)
        pixels.withUnsafeMutableBytes { arc4random_buf($0.baseAddress, $0.count) }
        let info = alpha ? CGImageAlphaInfo.premultipliedLast.rawValue : CGImageAlphaInfo.noneSkipLast.rawValue
        let context = try #require(CGContext(
            data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: bytesPerRow,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info
        ))
        return try #require(context.makeImage())
    }

    /// 撮った場所（GPS）・機種などの付加情報の付いた JPEG を作る
    static func makeJPEGWithGPS(width: Int, height: Int, orientation: Int = 1) throws -> Data {
        let image = try makeNoiseImage(width: width, height: height)
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil))
        let properties: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: 1.0,
            kCGImagePropertyOrientation: orientation,
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: 35.6812,
                kCGImagePropertyGPSLatitudeRef: "N",
                kCGImagePropertyGPSLongitude: 139.7671,
                kCGImagePropertyGPSLongitudeRef: "E",
            ],
            kCGImagePropertyTIFFDictionary: [
                kCGImagePropertyTIFFMake: "TestMaker",
                kCGImagePropertyTIFFModel: "TestCamera",
            ],
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifUserComment: "secret comment",
                kCGImagePropertyExifDateTimeOriginal: "2026:11:28 12:00:00",
            ],
        ]
        CGImageDestinationAddImage(destination, image, properties as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }

    /// JPEG の頭の部分（画像の本体の前）にある印の一覧
    static func jpegMarkers(_ data: Data) -> [UInt8] {
        let bytes = [UInt8](data)
        guard bytes.count > 4, bytes[0] == 0xFF, bytes[1] == 0xD8 else { return [] }
        var markers: [UInt8] = []
        var index = 2
        while index + 4 <= bytes.count, bytes[index] == 0xFF {
            let marker = bytes[index + 1]
            markers.append(marker)
            if marker == 0xDA { break } // ここから画像の本体
            let length = Int(bytes[index + 2]) << 8 | Int(bytes[index + 3])
            index += 2 + length
        }
        return markers
    }

    static func properties(_ data: Data) throws -> [CFString: Any] {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        return try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
    }

    @Test func 元の画像には位置情報がある() throws {
        // テストの前提を確かめる
        let input = try Self.makeJPEGWithGPS(width: 200, height: 100)
        let properties = try Self.properties(input)
        #expect(properties[kCGImagePropertyGPSDictionary] != nil)
        #expect(Self.jpegMarkers(input).contains(0xE1))
    }

    @Test func 大きな画像は長い辺2000px以下で1MiB以下になる() throws {
        let input = try Self.makeJPEGWithGPS(width: 4_000, height: 3_000)
        #expect(input.count > FeedbackLimits.imageBytesMax)

        let output = try ImageProcessor.makeJPEG(from: input)

        #expect(output.count <= 1_048_576)
        #expect(output.starts(with: [0xFF, 0xD8, 0xFF]))
        let properties = try Self.properties(output)
        let width = try #require(properties[kCGImagePropertyPixelWidth] as? Int)
        let height = try #require(properties[kCGImagePropertyPixelHeight] as? Int)
        #expect(max(width, height) <= 2_000)
        // 縦横の比は変えない
        #expect(abs(Double(width) / Double(height) - 4.0 / 3.0) < 0.01)
        #expect(properties[kCGImagePropertyGPSDictionary] == nil)
    }

    @Test func 付加情報を残さない() throws {
        let input = try Self.makeJPEGWithGPS(width: 800, height: 600)
        let output = try ImageProcessor.makeJPEG(from: input)

        let properties = try Self.properties(output)
        #expect(properties[kCGImagePropertyGPSDictionary] == nil)
        #expect(properties[kCGImagePropertyTIFFDictionary] == nil)
        let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
        #expect(exif[kCGImagePropertyExifUserComment] == nil)
        #expect(exif[kCGImagePropertyExifDateTimeOriginal] == nil)
        // Exif・XMP を入れる APP1 などの付加情報の部分そのものがない
        let markers = Self.jpegMarkers(output)
        #expect(markers.first == 0xE0)
        #expect(markers.last == 0xDA)
        #expect(markers.allSatisfy { !(0xE1...0xEF).contains($0) && $0 != 0xFE })
        // 元の付加情報の文字も残っていない
        let text = String(decoding: output, as: UTF8.self)
        #expect(!text.contains("TestCamera"))
        #expect(!text.contains("secret comment"))
    }

    @Test func 付加情報の部分だけを取り除く() throws {
        // SOI・APP0・APP1・COM・DQT・SOS・本体・EOI の並び
        let jpeg = Data([
            0xFF, 0xD8,
            0xFF, 0xE0, 0x00, 0x04, 0x4A, 0x46,
            0xFF, 0xE1, 0x00, 0x05, 0x47, 0x50, 0x53,
            0xFF, 0xFE, 0x00, 0x03, 0x41,
            0xFF, 0xDB, 0x00, 0x03, 0x01,
            0xFF, 0xDA, 0x00, 0x03, 0x02, 0x11, 0x22, 0xFF, 0xD9,
        ])
        let stripped = try #require(ImageProcessor.stripMetadata(jpeg))
        #expect(stripped == Data([
            0xFF, 0xD8,
            0xFF, 0xE0, 0x00, 0x04, 0x4A, 0x46,
            0xFF, 0xDB, 0x00, 0x03, 0x01,
            0xFF, 0xDA, 0x00, 0x03, 0x02, 0x11, 0x22, 0xFF, 0xD9,
        ]))
        #expect(ImageProcessor.stripMetadata(Data([0x89, 0x50])) == nil)
    }

    @Test func 写真の向きを絵に反映する() throws {
        // 向き 6（右に 90 度回す）の 300×100 は、縦長の 100×300 になる
        let input = try Self.makeJPEGWithGPS(width: 300, height: 100, orientation: 6)
        let output = try ImageProcessor.makeJPEG(from: input)
        let properties = try Self.properties(output)
        #expect(properties[kCGImagePropertyPixelWidth] as? Int == 100)
        #expect(properties[kCGImagePropertyPixelHeight] as? Int == 300)
        // 向きの印は付けない（付けると二重に回る）
        #expect((properties[kCGImagePropertyOrientation] as? Int ?? 1) == 1)
    }

    @Test func 小さな画像は大きくしない() throws {
        let input = try Self.makeJPEGWithGPS(width: 320, height: 240)
        let properties = try Self.properties(try ImageProcessor.makeJPEG(from: input))
        #expect(properties[kCGImagePropertyPixelWidth] as? Int == 320)
        #expect(properties[kCGImagePropertyPixelHeight] as? Int == 240)
    }

    @Test func 透明のあるPNGもJPEGにする() throws {
        let image = try Self.makeNoiseImage(width: 500, height: 400, alpha: true)
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))

        let url = FileManager.default.temporaryDirectory.appending(path: "feedbackkit-\(UUID().uuidString).png")
        try (data as Data).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        let output = try ImageProcessor.makeJPEG(from: url)
        #expect(output.starts(with: [0xFF, 0xD8, 0xFF]))
        #expect(output.count <= FeedbackLimits.imageBytesMax)
    }

    @Test func 画像でないものは読めない() {
        #expect(throws: ImageProcessor.Failure.unreadable) {
            try ImageProcessor.makeJPEG(from: Data("hello".utf8))
        }
    }
}
