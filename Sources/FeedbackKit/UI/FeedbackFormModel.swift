import AppKit
import Foundation
import Observation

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
    private(set) var errorMessage: String?
    /// 画像についての知らせ（3 枚を超えた・読めなかった）
    private(set) var imageMessage: String?
    /// 受け付けられたときの返事。nil でなければ「受け付けました」の画面を出す
    private(set) var accepted: AcceptedReport?
    /// 「一緒に送る情報」の一覧を開いているか。フォームを開くたびに閉じた状態から始める
    var isContextExpanded = false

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

    /// 一緒に送る情報（送る前に見せる。不具合・改善の依頼のどちらでも同じ）
    var contextItems: [ContextItem] {
        ReportBuilder.context(system: systemInfo, settings: configuration.settings)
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
            errorMessage = FormText.fixProblems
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
                applyServerProblems(fields)
            }
        }
    }

    /// 中継が返した項目ごとの理由（invalid_request の fields）を、項目の問題として出す
    private func applyServerProblems(_ fields: [String: String]) {
        for (key, code) in fields {
            guard let field = FeedbackField(rawValue: key) else { continue }
            problems[field] = Self.problem(for: field, code: code)
        }
    }

    /// 中継の invalid_request の fields の理由を、項目の問題にする
    static func problem(for field: FeedbackField, code: String) -> FieldProblem {
        guard code == "too_long", let limit = field.limit else { return .missing }
        return .tooLong(limit: limit)
    }

    /// ウインドウを閉じたとき。次に開いたときの始まりの状態にする（書きかけと画像は残す）
    func windowDidClose() {
        // 知らせは「送る」を押した結果なので、開き直したときには出さない
        // （足りない項目があれば、次に「送る」を押したときにまた出す）
        problems = [:]
        errorMessage = nil
        imageMessage = nil
        // 「一緒に送る情報」は、開くたびに閉じた状態から始める
        isContextExpanded = false
        // 受け付けたあとに閉じたら、次は新しいフォームから始める
        if accepted != nil { startOver() }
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

    func addImages(sources: [ImageSource]) {
        // 送っている間に足すと、送れたときに送っていない画像まで消えるので受けない
        guard !isSending else { return }
        imageMessage = nil
        let room = FeedbackLimits.imageCountMax - images.count - processingCount
        if sources.count > room {
            imageMessage = FormText.tooManyImages
        }
        for source in sources.prefix(max(room, 0)) {
            processingCount += 1
            Task {
                let result = await ImageProcessor.process(source)
                processingCount -= 1
                switch result {
                case .success(let jpeg):
                    if let thumbnail = NSImage(data: jpeg) {
                        images.append(AttachedImage(jpeg: jpeg, thumbnail: thumbnail))
                    } else {
                        imageMessage = FormText.unreadableImage
                    }
                case .failure:
                    imageMessage = FormText.unreadableImage
                }
            }
        }
    }

    // MARK: - 貼り付け

    /// 貼り付けの中身に画像があれば添付する。添付したら true（文字の貼り付けは行わない）
    func pasteImages(from pasteboard: NSPasteboard) -> Bool {
        guard !isSending, let sources = PasteboardImages.sources(in: pasteboard) else { return false }
        addImages(sources: sources)
        return true
    }
}
