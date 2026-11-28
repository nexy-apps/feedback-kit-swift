import AppKit
import Foundation
import Observation
import UniformTypeIdentifiers

/// アプリから渡してもらうもの
struct FeedbackConfiguration: Equatable, Sendable {
    var appID: String
    var appName: String
    var endpoint: URL
    var settings: [FeedbackSetting]
}

/// 添付した画像（縮めたあとの JPEG と、見本の絵）
struct AttachedImage: Identifiable {
    let id = UUID()
    let jpeg: Data
    let thumbnail: NSImage
}

/// フォームの中身と、送る動き
@MainActor
@Observable
final class FeedbackFormModel {
    var configuration: FeedbackConfiguration
    var draft = FeedbackDraft()
    private(set) var images: [AttachedImage] = []
    /// 縮めている途中の画像の数
    private(set) var processingCount = 0
    private(set) var isSending = false
    /// 「送る」を押したときに見つかった項目の問題
    private(set) var problems: [FeedbackField: FieldProblem] = [:]
    /// 送れなかったときなどに出す文
    var errorMessage: String?
    /// 画像についての知らせ（3 枚を超えた・読めなかった）
    var imageMessage: String?
    /// 受け付けられたときの返事。nil でなければ「受け付けました」の画面を出す
    private(set) var accepted: AcceptedReport?

    @ObservationIgnored let client: FeedbackClient
    @ObservationIgnored let clientIDStore: ClientIDStore
    @ObservationIgnored let systemInfo: SystemInfo

    init(
        configuration: FeedbackConfiguration,
        client: FeedbackClient = FeedbackClient(),
        clientIDStore: ClientIDStore = ClientIDStore(),
        systemInfo: SystemInfo = .current()
    ) {
        self.configuration = configuration
        self.client = client
        self.clientIDStore = clientIDStore
        self.systemInfo = systemInfo
    }

    /// いまの種類で一緒に送る情報（送る前に見せる）
    var contextItems: [ContextItem] {
        ReportBuilder.context(for: draft.kind, system: systemInfo, settings: configuration.settings)
    }

    /// 画像を足せるか（送っている間は足せない）
    var canAddImages: Bool { !isSending && images.count + processingCount < FeedbackLimits.imageCountMax }

    /// 「送る」を押せるか
    var canSend: Bool { !isSending && processingCount == 0 }

    /// 書いた項目の問題を直したら、その項目の知らせを消す
    func clearProblemIfFixed() {
        guard !problems.isEmpty else { return }
        let current = ReportBuilder.validate(draft)
        problems = problems.filter { current[$0.key] != nil }
    }

    // MARK: - 送る

    func send() async {
        guard canSend else { return }
        errorMessage = nil
        problems = ReportBuilder.validate(draft)
        guard problems.isEmpty else {
            errorMessage = "赤い字の項目を直してから送ってください。"
            return
        }

        isSending = true
        defer { isSending = false }

        let payload = ReportBuilder.payload(
            draft: draft,
            appID: configuration.appID,
            context: contextItems,
            clientID: clientIDStore.clientID()
        )
        let result = await client.submit(
            endpoint: configuration.endpoint,
            payload: payload,
            images: images.map(\.jpeg)
        )
        switch result {
        case .success(let report):
            // 送れたら書きかけを消す
            accepted = report
            draft = FeedbackDraft()
            images = []
            imageMessage = nil
        case .failure(let failure):
            // 失敗したら書きかけと画像を残す
            errorMessage = failure.message
            if case .invalidRequest(let fields) = failure {
                for (key, code) in fields {
                    if let field = FeedbackField(rawValue: key) {
                        problems[field] = Self.problem(for: field, code: code)
                    }
                }
            }
        }
    }

    /// 中継の invalid_request の fields の理由を、項目の問題にする
    static func problem(for field: FeedbackField, code: String) -> FieldProblem {
        guard code == "too_long" else { return .missing }
        return .tooLong(limit: field == .title ? FeedbackLimits.titleMax : FeedbackLimits.textMax)
    }

    /// 「受け付けました」の画面から、新しく書き始める
    func startOver() {
        accepted = nil
        errorMessage = nil
        problems = [:]
    }

    // MARK: - 画像

    func removeImage(_ id: AttachedImage.ID) {
        images.removeAll { $0.id == id }
        imageMessage = nil
    }

    /// ファイルの URL から添付する（ドラッグ・ファイルを選ぶ）
    func addImages(urls: [URL]) {
        addImages(sources: urls.map { .url($0) })
    }

    /// 貼り付けた・ドラッグされた画像のデータから添付する
    func addImages(data: [Data]) {
        addImages(sources: data.map { .data($0) })
    }

    enum ImageSource: Sendable {
        case url(URL)
        case data(Data)
    }

    func addImages(sources: [ImageSource]) {
        // 送っている間に足すと、送れたときに送っていない画像まで消えるので受けない
        guard !isSending else { return }
        imageMessage = nil
        let room = FeedbackLimits.imageCountMax - images.count - processingCount
        if sources.count > room {
            imageMessage = "画像は \(FeedbackLimits.imageCountMax) 枚まで添付できます。"
        }
        for source in sources.prefix(max(room, 0)) {
            processingCount += 1
            Task {
                let result = await Self.process(source)
                processingCount -= 1
                switch result {
                case .success(let jpeg):
                    guard let thumbnail = NSImage(data: jpeg) else {
                        imageMessage = "画像として読めないファイルがありました。"
                        return
                    }
                    images.append(AttachedImage(jpeg: jpeg, thumbnail: thumbnail))
                case .failure:
                    imageMessage = "画像として読めないファイルがありました。"
                }
            }
        }
    }

    /// 画像を縮める（重いので画面の動きとは別のところで行う）
    nonisolated static func process(_ source: ImageSource) async -> Result<Data, ImageProcessor.Failure> {
        await Task.detached(priority: .userInitiated) {
            do {
                switch source {
                case .url(let url):
                    // ファイルを選ぶ画面で選んだファイルは、読む間だけ許可を得る
                    let accessing = url.startAccessingSecurityScopedResource()
                    defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                    return .success(try ImageProcessor.makeJPEG(from: url))
                case .data(let data):
                    return .success(try ImageProcessor.makeJPEG(from: data))
                }
            } catch let failure as ImageProcessor.Failure {
                return .failure(failure)
            } catch {
                return .failure(.unreadable)
            }
        }.value
    }

    // MARK: - 貼り付け

    /// 貼り付けの中身に画像があれば添付する。添付したら true（文字の貼り付けは行わない）。
    /// 画像のファイルか、文字を含まない画像のデータのときだけ画像として扱う
    /// （文字と画像の両方があるときは、ふつうの文字の貼り付けにする）
    func pasteImages(from pasteboard: NSPasteboard) -> Bool {
        guard !isSending else { return false }
        let urls = Self.imageFileURLs(in: pasteboard)
        if !urls.isEmpty {
            addImages(urls: urls)
            return true
        }
        let types = pasteboard.types ?? []
        if types.contains(.string) { return false }
        let imageTypes: [NSPasteboard.PasteboardType] = [
            .png, .tiff,
            NSPasteboard.PasteboardType(UTType.jpeg.identifier),
            NSPasteboard.PasteboardType(UTType.heic.identifier),
        ]
        guard let type = imageTypes.first(where: types.contains), let data = pasteboard.data(forType: type) else {
            return false
        }
        addImages(data: [data])
        return true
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
