import SwiftUI

/// フォームの画面（送ったあとは「受け付けました」の画面に替わる）
struct FeedbackFormView: View {
    @Bindable var model: FeedbackFormModel
    /// ウインドウを閉じる
    var onClose: () -> Void

    var body: some View {
        Group {
            if let accepted = model.accepted {
                AcceptedView(accepted: accepted, onStartOver: model.startOver, onClose: onClose)
            } else {
                form
            }
        }
        .frame(minWidth: 520, minHeight: 560)
    }

    private var form: some View {
        VStack(spacing: 0) {
            kindPicker
                .padding(.vertical, 12)
            Divider()
            ScrollView {
                fields
                    .padding(20)
                    // 送っている間は書き換えられないようにする（送れたら書きかけを消すため）
                    .disabled(model.isSending)
            }
            Divider()
            footer
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
        }
        .onChange(of: model.draft) { model.clearProblemIfFixed() }
    }

    /// 上のタブ（不具合・改善の依頼）
    private var kindPicker: some View {
        Picker(FormText.kindPicker, selection: $model.draft.kind) {
            ForEach(FeedbackKind.allCases, id: \.self) { kind in
                Text(kind.label).tag(kind)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
        .disabled(model.isSending)
    }

    /// 題名・いまのタブの項目・画像・一緒に送る情報
    private var fields: some View {
        VStack(alignment: .leading, spacing: 16) {
            TitleField(text: $model.draft.title, problem: model.problems[.title])

            // いまの種類のタブの項目を、決まった順に並べる
            ForEach(model.draft.kind.fields, id: \.self) { field in
                if let keyPath = field.textKeyPath {
                    TextArea(field: field, text: $model.draft[dynamicMember: keyPath], problem: model.problems[field])
                } else {
                    FrequencyPicker(selection: $model.draft.frequency, problem: model.problems[field])
                }
            }

            ImageAttachmentArea(model: model)
            ContextPreview(items: model.contextItems, isExpanded: $model.isContextExpanded)
        }
    }

    /// 公開についての文・送れなかったときの知らせ・「送る」
    private var footer: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(FormText.publicNotice)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(alignment: .center, spacing: 12) {
                if let message = model.errorMessage {
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
                Spacer(minLength: 0)
                if model.isSending {
                    ProgressView().controlSize(.small)
                    Text(FormText.sending).foregroundStyle(.secondary)
                }
                Button(FormText.send) {
                    // 変換中の文字があれば確定させてから送る
                    CompositionCommitter.endEditing(in: NSApp.keyWindow)
                    Task { await model.send() }
                }
                .keyboardShortcut(.return, modifiers: .command)
                .buttonStyle(.borderedProminent)
                .disabled(!model.canSend)
                .help(FormText.sendHelp)
            }
        }
    }
}
