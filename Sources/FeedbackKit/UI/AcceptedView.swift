import SwiftUI

/// 「受け付けました」の画面。Issue の URL があれば「経過を見る」のリンクも出す（仕様の 8・12 の節）
struct AcceptedView: View {
    let accepted: AcceptedReport
    let onStartOver: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 48))
                .foregroundStyle(.green)
            Text(FormText.accepted)
                .font(.title2.bold())
            // 非公開のリポジトリのアプリでは URL がないので、「受け付けました」だけにする
            if let url = accepted.issueUrl {
                Text(FormText.issueNotice)
                Link(destination: url) {
                    Label(FormText.viewProgress, systemImage: "arrow.up.right.square")
                }
            }
            HStack(spacing: 12) {
                Button(FormText.writeAnother, action: onStartOver)
                Button(FormText.close, action: onClose)
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 8)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
