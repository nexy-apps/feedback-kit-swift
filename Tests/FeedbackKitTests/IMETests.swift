import AppKit
import SwiftUI
import Testing
@testable import FeedbackKit

/// 日本語などの変換中にほかの欄へ移ったとき、変換中の文字が確定して残ること
@MainActor
struct IMETests {
    /// フォームをウインドウに載せ、文の欄（複数行）と題名の欄を探す
    struct Form {
        let model: FeedbackFormModel
        let window: NSWindow
        let textViews: [NSTextView]
        let titleField: NSTextField
    }

    static func makeForm() throws -> Form {
        let model = FormModelTests.makeModel(transport: FakeTransport([]))
        let host = NSHostingView(rootView: FeedbackFormView(model: model) {})
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 900), styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))

        func allViews(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(allViews) }
        let views = allViews(host)
        let textViews = views.compactMap { $0 as? NSTextView }
        let titleField = try #require(views.compactMap { $0 as? NSTextField }.first { $0.isEditable })
        // 不具合のタブの文の欄は 3 つ（何をしたら・何が起きたか・どうなってほしかったか）
        #expect(textViews.count == 3)
        return Form(model: model, window: window, textViews: textViews, titleField: titleField)
    }

    /// 「あ」を確定させたあと「にほんご」を変換中にしてから、next にフォーカスを移す
    static func typeAndLeave(_ textView: NSTextView, in window: NSWindow, to next: NSResponder) {
        window.makeFirstResponder(textView)
        textView.insertText("あ", replacementRange: NSRange(location: NSNotFound, length: 0))
        textView.setMarkedText("にほんご", selectedRange: NSRange(location: 4, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        #expect(textView.hasMarkedText())
        window.makeFirstResponder(next)
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
    }

    /// 変換中の文字を入れる（「あ」を確定させたあと「にほんご」を変換中にする）
    static func compose(_ textView: NSTextView, in window: NSWindow) {
        window.makeFirstResponder(textView)
        textView.insertText("あ", replacementRange: NSRange(location: NSNotFound, length: 0))
        textView.setMarkedText("にほんご", selectedRange: NSRange(location: 4, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        #expect(textView.hasMarkedText())
    }

    /// ウインドウの左上の空いているところ（種類のタブの左）
    static let blankPoint = NSPoint(x: 10, y: 890)

    @Test func 空いているところをクリックすると確定してフォーカスが外れる() throws {
        let form = try Self.makeForm()
        let steps = form.textViews[0]
        Self.compose(steps, in: form.window)
        CompositionCommitter.endEditingIfOutside(clickAt: Self.blankPoint, in: form.window)
        #expect(form.window.firstResponder !== steps)
        #expect(steps.string == "あにほんご")
        #expect(form.model.draft.steps == "あにほんご")
    }

    @Test func 題名を書いているときも空いているところで確定する() throws {
        let form = try Self.makeForm()
        form.window.makeFirstResponder(form.titleField)
        let editor = try #require(form.window.fieldEditor(false, for: form.titleField) as? NSTextView)
        Self.compose(editor, in: form.window)
        CompositionCommitter.endEditingIfOutside(clickAt: Self.blankPoint, in: form.window)
        #expect(form.model.draft.title == "あにほんご")
    }

    @Test func 書いている欄の中をクリックしてもフォーカスは外れない() throws {
        let form = try Self.makeForm()
        let steps = form.textViews[0]
        Self.compose(steps, in: form.window)
        let container = try #require(steps.enclosingScrollView)
        let inside = container.convert(NSPoint(x: container.bounds.midX, y: container.bounds.midY), to: nil)
        CompositionCommitter.endEditingIfOutside(clickAt: inside, in: form.window)
        #expect(form.window.firstResponder === steps)
        #expect(steps.hasMarkedText())
    }

    @Test func ほかのウインドウに移ると確定してカーソルは欄に残る() throws {
        let form = try Self.makeForm()
        let steps = form.textViews[0]
        Self.compose(steps, in: form.window)
        CompositionCommitter.commitMarkedText(in: form.window)
        #expect(form.window.firstResponder === steps)
        #expect(!steps.hasMarkedText())
        #expect(form.model.draft.steps == "あにほんご")
    }

    @Test func 題名もほかのウインドウに移ると確定する() throws {
        let form = try Self.makeForm()
        form.window.makeFirstResponder(form.titleField)
        let editor = try #require(form.window.fieldEditor(false, for: form.titleField) as? NSTextView)
        Self.compose(editor, in: form.window)
        CompositionCommitter.commitMarkedText(in: form.window)
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        #expect(!editor.hasMarkedText())
        #expect(form.model.draft.title == "あにほんご")
    }

    @Test func 文の欄からほかの文の欄へ移ると確定する() throws {
        let form = try Self.makeForm()
        let steps = form.textViews[0]
        Self.typeAndLeave(steps, in: form.window, to: form.textViews[1])
        #expect(!steps.hasMarkedText())
        #expect(steps.string == "あにほんご")
        #expect(form.model.draft.steps == "あにほんご")
    }

    @Test func 文の欄から題名へ移ると確定する() throws {
        let form = try Self.makeForm()
        let actual = form.textViews[1]
        Self.typeAndLeave(actual, in: form.window, to: form.titleField)
        #expect(actual.string == "あにほんご")
        #expect(form.model.draft.actual == "あにほんご")
    }

    @Test func 題名から文の欄へ移ると確定する() throws {
        let form = try Self.makeForm()
        form.window.makeFirstResponder(form.titleField)
        let editor = try #require(form.window.fieldEditor(false, for: form.titleField) as? NSTextView)
        Self.typeAndLeave(editor, in: form.window, to: form.textViews[0])
        #expect(form.model.draft.title == "あにほんご")
    }

    @Test func 変換中の文字は確定するまで書きかけに入れない() throws {
        let form = try Self.makeForm()
        let steps = form.textViews[0]
        form.window.makeFirstResponder(steps)
        steps.insertText("あ", replacementRange: NSRange(location: NSNotFound, length: 0))
        steps.setMarkedText("にほんご", selectedRange: NSRange(location: 4, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        #expect(form.model.draft.steps == "あ")
        // 確定（変換中の文字を入れる）すると入る
        steps.insertText("日本語", replacementRange: steps.markedRange())
        #expect(form.model.draft.steps == "あ日本語")
    }

    @Test func 書きかけを替えると欄も替わる() throws {
        let form = try Self.makeForm()
        form.model.draft.steps = "外から入れた"
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
        #expect(form.textViews[0].string == "外から入れた")
    }
}
