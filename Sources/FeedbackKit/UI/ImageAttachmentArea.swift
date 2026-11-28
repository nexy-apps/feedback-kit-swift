import SwiftUI
import UniformTypeIdentifiers

/// 画像を添付するところ（ドラッグ・⌘V・ファイルを選ぶ）と、添付した画像の見本
struct ImageAttachmentArea: View {
    let model: FeedbackFormModel
    @State private var isTargeted = false
    @State private var isImporterPresented = false

    private let side: CGFloat = 84

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("画像").fontWeight(.medium)
                Text("任意・\(FeedbackLimits.imageCountMax) 枚まで・公開されません")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 10) {
                ForEach(model.images) { image in
                    thumbnail(image)
                }
                ForEach(0..<model.processingCount, id: \.self) { _ in
                    ProgressView()
                        .controlSize(.small)
                        .frame(width: side, height: side)
                        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 6))
                }
                if model.canAddImages {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("ここにドラッグするか、⌘V で貼り付け")
                            .foregroundStyle(.secondary)
                        Button("ファイルを選ぶ…") { isImporterPresented = true }
                    }
                    .font(.callout)
                    .padding(.leading, 4)
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: side + 20, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 6)
                    .strokeBorder(
                        isTargeted ? Color.accentColor : Color(nsColor: .separatorColor),
                        style: StrokeStyle(lineWidth: isTargeted ? 2 : 1, dash: [5, 3])
                    )
            }
            .contentShape(Rectangle())
            .onDrop(of: [.fileURL, .image], isTargeted: $isTargeted, perform: handleDrop)

            if let message = model.imageMessage {
                Text(message).font(.caption).foregroundStyle(.orange)
            }
        }
        .fileImporter(
            isPresented: $isImporterPresented,
            allowedContentTypes: [.image],
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result {
                model.addImages(urls: urls)
            }
        }
    }

    private func thumbnail(_ image: AttachedImage) -> some View {
        Image(nsImage: image.thumbnail)
            .resizable()
            .scaledToFill()
            .frame(width: side, height: side)
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay {
                RoundedRectangle(cornerRadius: 6).stroke(Color(nsColor: .separatorColor))
            }
            .overlay(alignment: .topTrailing) {
                Button {
                    model.removeImage(image.id)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .black.opacity(0.6))
                        .font(.system(size: 18))
                }
                .buttonStyle(.plain)
                .padding(4)
                .help("この画像を外す")
                .accessibilityLabel("この画像を外す")
            }
    }

    /// ドロップされたものを読む。ファイルなら URL で、画像のデータならデータで添付する
    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        let model = model
        var accepted = false
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                accepted = true
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { return }
                    Task { @MainActor in model.addImages(urls: [url]) }
                }
            } else if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
                accepted = true
                provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                    guard let data else { return }
                    Task { @MainActor in model.addImages(data: [data]) }
                }
            }
        }
        return accepted
    }
}
