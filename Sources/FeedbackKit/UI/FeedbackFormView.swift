import SwiftUI
import UniformTypeIdentifiers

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
            Picker("種類", selection: $model.draft.kind) {
                ForEach(FeedbackKind.allCases, id: \.self) { kind in
                    Text(kind.label).tag(kind)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .disabled(model.isSending)
            .padding(.vertical, 12)

            Divider()

            ScrollView {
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
                .padding(20)
                // 送っている間は書き換えられないようにする（送れたら書きかけを消すため）
                .disabled(model.isSending)
            }

            Divider()
            footer
        }
        .onChange(of: model.draft) { model.clearProblemIfFixed() }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("送った内容は GitHub で公開されます。画像は公開されません（作者だけが見ます）")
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
                    Text("送っています…").foregroundStyle(.secondary)
                }
                Button("送る") {
                    // 変換中の文字があれば確定させてから送る（欄からフォーカスを外すと確定する）
                    NSApp.keyWindow?.makeFirstResponder(nil)
                    Task { await model.send() }
                }
                .keyboardShortcut(.return, modifiers: .command)
                .buttonStyle(.borderedProminent)
                .disabled(!model.canSend)
                .help("⌘↩ でも送れます")
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }
}

// MARK: - 項目

private extension FeedbackField {
    /// 見出しの横に出す「必須」「任意」
    var requirementNote: String { isRequired ? "必須" : "任意" }
}

/// 項目の見出し（名前・必須か任意か・文字数）
private struct FieldHeader: View {
    let title: String
    let note: String
    var count: Int = 0
    var limit: Int?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(title).fontWeight(.medium)
            Text(note).font(.caption).foregroundStyle(.secondary)
            Spacer()
            // 上限の 8 割を超えたら文字数を出す
            if let limit, count > limit * 8 / 10 {
                Text("\(count.formatted()) / \(limit.formatted())")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(count > limit ? Color.red : Color.secondary)
            }
        }
    }
}

/// 項目の下に出す問題の文
private struct ProblemText: View {
    let problem: FieldProblem?

    var body: some View {
        if let problem {
            Text(problem.message).font(.caption).foregroundStyle(.red)
        }
    }
}

private struct TitleField: View {
    @Binding var text: String
    let problem: FieldProblem?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            FieldHeader(
                title: FeedbackField.title.label,
                note: FeedbackField.title.requirementNote + "・短く",
                count: FeedbackLimits.count(text),
                limit: FeedbackField.title.limit
            )
            TextField(FeedbackField.title.label, text: $text, prompt: Text("例：ウインドウが閉じない"))
                .textFieldStyle(.roundedBorder)
                .labelsHidden()
                .overlay {
                    if problem != nil {
                        RoundedRectangle(cornerRadius: 5).stroke(Color.red)
                    }
                }
            ProblemText(problem: problem)
        }
    }
}

private struct TextArea: View {
    let field: FeedbackField
    @Binding var text: String
    let problem: FieldProblem?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            FieldHeader(
                title: field.label,
                note: field.requirementNote,
                count: FeedbackLimits.count(text),
                limit: field.limit
            )
            CommittingTextEditor(text: $text, accessibilityLabel: field.label)
                .padding(4)
                .frame(minHeight: 64, maxHeight: 160)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 5))
                .overlay {
                    RoundedRectangle(cornerRadius: 5)
                        .stroke(problem != nil ? Color.red : Color(nsColor: .separatorColor))
                }
            ProblemText(problem: problem)
        }
    }
}

private struct FrequencyPicker: View {
    @Binding var selection: Frequency?
    let problem: FieldProblem?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            FieldHeader(title: FeedbackField.frequency.label, note: FeedbackField.frequency.requirementNote)
            Picker(FeedbackField.frequency.label, selection: $selection) {
                ForEach(Frequency.allCases, id: \.self) { frequency in
                    Text(frequency.label).tag(Optional(frequency))
                }
            }
            .pickerStyle(.radioGroup)
            .horizontalRadioGroupLayout()
            .labelsHidden()
            ProblemText(problem: problem)
        }
    }
}

// MARK: - 一緒に送る情報

/// 一緒に送る情報。初めは閉じていて、1 行の説明だけを出す。行を押すと中身の一覧が開く
private struct ContextPreview: View {
    let items: [ContextItem]
    @Binding var isExpanded: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // 行のどこを押しても開け閉めできるよう、行全体をボタンにする
            Button {
                withAnimation(.easeInOut(duration: 0.15)) { isExpanded.toggle() }
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    Text("一緒に送る情報（\(items.count) 件）").fontWeight(.medium)
                    Text("版・macOS・Mac の種類・アプリの設定など。個人の情報は含みません")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(isExpanded ? "開いています" : "閉じています")
            .accessibilityHint("押すと、一緒に送る情報の一覧を開け閉めします")

            if isExpanded {
                list
            }
        }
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

// MARK: - 受け付けました

private struct AcceptedView: View {
    let accepted: AcceptedReport
    let onStartOver: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 48))
                .foregroundStyle(.green)
            Text("受け付けました")
                .font(.title2.bold())
            if let url = accepted.issueUrl {
                Text("返事や経過は、Issue のページに書きます")
                Link(destination: url) {
                    Label("経過を見る", systemImage: "arrow.up.right.square")
                }
            }
            HStack(spacing: 12) {
                Button("続けて書く", action: onStartOver)
                Button("閉じる", action: onClose)
                    .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 8)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
