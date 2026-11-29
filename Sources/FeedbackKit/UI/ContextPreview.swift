import SwiftUI

/// 一緒に送る情報。初めは閉じていて、1 行の説明だけを出す。行を押すと中身の一覧が開く（仕様の 12 の節）
struct ContextPreview: View {
    let items: [ContextItem]
    @Binding var isExpanded: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // 行のどこを押しても開け閉めできるよう、行全体をボタンにする
            // （DisclosureGroup は三角の印しか押せないため）
            Button {
                withAnimation(.easeInOut(duration: 0.15)) { isExpanded.toggle() }
            } label: {
                summary
            }
            .buttonStyle(.plain)
            .accessibilityValue(isExpanded ? FormText.contextExpanded : FormText.contextCollapsed)
            .accessibilityHint(FormText.contextHint)

            if isExpanded {
                list
            }
        }
    }

    /// 閉じていても見える 1 行
    private var summary: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .rotationEffect(.degrees(isExpanded ? 90 : 0))
            Text(FormText.contextTitle(count: items.count)).fontWeight(.medium)
            Text(FormText.contextDescription)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }

    /// 中身の一覧（名前と値）
    private var list: some View {
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 4) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                GridRow {
                    Text(item.name)
                        .foregroundStyle(.secondary)
                        .gridColumnAlignment(.leading)
                    Text(item.value)
                        .textSelection(.enabled)
                }
            }
        }
        .font(.callout)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 6))
    }
}
