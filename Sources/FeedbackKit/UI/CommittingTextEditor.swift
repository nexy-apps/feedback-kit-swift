import AppKit
import SwiftUI

/// 複数行の文の欄。
/// SwiftUI の TextEditor は、日本語などの変換中にほかの欄へ移ると、変換中の文字を捨ててしまう。
/// そこで NSTextView を使い、フォーカスが離れるときに変換中の文字を確定させる
struct CommittingTextEditor: NSViewRepresentable {
    @Binding var text: String
    var accessibilityLabel: String
    @Environment(\.isEnabled) private var isEnabled

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let textView = CommittingTextView()
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.drawsBackground = false
        textView.font = .preferredFont(forTextStyle: .body)
        textView.textColor = .textColor
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.string = text
        textView.delegate = context.coordinator
        textView.setAccessibilityLabel(accessibilityLabel)
        textView.onCommitMarkedText = { [weak coordinator = context.coordinator, weak textView] in
            guard let textView else { return }
            coordinator?.push(textView.string)
        }

        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.documentView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.text = $text
        guard let textView = scrollView.documentView as? NSTextView else { return }
        // 送っている間などは書き換えられないようにする（SwiftUI の disabled は NSTextView には届かないため）
        textView.isEditable = isEnabled
        textView.textColor = isEnabled ? .textColor : .disabledControlTextColor
        // 変換中は書き換えない（書き換えると変換が切れる）
        if !textView.hasMarkedText(), textView.string != text {
            textView.string = text
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var text: Binding<String>

        init(text: Binding<String>) {
            self.text = text
        }

        func push(_ value: String) {
            if text.wrappedValue != value { text.wrappedValue = value }
        }

        func textDidChange(_ notification: Notification) {
            // 変換中の文字は、確定するまで書きかけに入れない
            guard let textView = notification.object as? NSTextView, !textView.hasMarkedText() else { return }
            push(textView.string)
        }
    }
}

/// フォーカスが離れるときに、変換中の文字を確定させる NSTextView
final class CommittingTextView: NSTextView {
    /// 変換中の文字を確定させたあとに呼ぶ
    var onCommitMarkedText: (() -> Void)?

    override func resignFirstResponder() -> Bool {
        commitMarkedText()
        return super.resignFirstResponder()
    }

    /// 変換中の文字をふつうの文字にし、入力の仕組みの側の変換も終わらせる（二重に入らないように）
    func commitMarkedText() {
        guard hasMarkedText() else { return }
        unmarkText()
        inputContext?.discardMarkedText()
        onCommitMarkedText?()
    }
}
