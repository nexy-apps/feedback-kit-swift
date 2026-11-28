import AppKit

/// 日本語などの変換中の文字を、書いている欄からフォーカスが外れたときに確定させる。
/// macOS では、空いているところや選択肢をクリックしても欄からフォーカスが外れないので、
/// ウェブのフォームと同じく「いまの欄の外を触ったら確定」にそろえる
@MainActor
enum CompositionCommitter {
    /// いま書いている欄（題名の欄ならフィールドエディタ）。なければ nil
    static func editingTextView(in window: NSWindow) -> NSTextView? {
        window.firstResponder as? NSTextView
    }

    /// 書いている欄を囲む view（題名の欄はその NSTextField、複数行の欄はスクロールの枠）
    static func editingContainer(of textView: NSTextView) -> NSView {
        if textView.isFieldEditor, let field = textView.delegate as? NSView { return field }
        return textView.enclosingScrollView ?? textView
    }

    /// ウインドウの中をクリックしたとき、書いている欄の外なら、欄からフォーカスを外す（変換中の文字は確定する）。
    /// point はウインドウの座標
    static func endEditingIfOutside(clickAt point: NSPoint, in window: NSWindow) {
        guard let textView = editingTextView(in: window) else { return }
        if let hit = window.contentView?.hitTest(point), hit.isDescendant(of: editingContainer(of: textView)) {
            return
        }
        window.makeFirstResponder(nil)
    }

    /// フォーカスは動かさずに、変換中の文字だけを確定させる（ほかのウインドウやアプリに移ったとき・閉じるとき）
    static func commitMarkedText(in window: NSWindow) {
        guard let textView = editingTextView(in: window), textView.hasMarkedText() else { return }
        if let committing = textView as? CommittingTextView {
            committing.commitMarkedText()
        } else {
            // 題名の欄：確定させたことを欄に知らせ、書きかけにも入るようにする
            textView.unmarkText()
            textView.inputContext?.discardMarkedText()
            textView.didChangeText()
        }
    }
}
