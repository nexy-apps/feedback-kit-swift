import SwiftUI

// フォームの項目の部品（見出し・入力・問題の文）

extension FeedbackField {
    /// 見出しの横に出す「必須」「任意」
    var requirementNote: String { isRequired ? FormText.required : FormText.optional }
}

/// 項目の見出し（名前・説明・文字数）
struct FieldHeader: View {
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

/// 項目の入れ物。見出し・入力・問題の文（赤い字）を縦に並べる
struct FormField<Content: View>: View {
    let title: String
    let note: String
    var count: Int = 0
    var limit: Int?
    let problem: FieldProblem?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            FieldHeader(title: title, note: note, count: count, limit: limit)
            content
            if let problem {
                Text(problem.message).font(.caption).foregroundStyle(.red)
            }
        }
    }
}

extension View {
    /// 問題のある項目の入力を、赤い枠で囲む
    func errorOutline(_ isError: Bool) -> some View {
        overlay {
            if isError {
                RoundedRectangle(cornerRadius: 5).stroke(Color.red)
            }
        }
    }
}

/// 題名（1 行）
struct TitleField: View {
    @Binding var text: String
    let problem: FieldProblem?

    private let field = FeedbackField.title

    var body: some View {
        FormField(
            title: field.label,
            note: field.requirementNote + "・" + FormText.titleNote,
            count: FeedbackLimits.count(text),
            limit: field.limit,
            problem: problem
        ) {
            TextField(field.label, text: $text, prompt: Text(FormText.titlePlaceholder))
                .textFieldStyle(.roundedBorder)
                .labelsHidden()
                .errorOutline(problem != nil)
        }
    }
}

/// 文で書く項目（複数行）
struct TextArea: View {
    let field: FeedbackField
    @Binding var text: String
    let problem: FieldProblem?

    var body: some View {
        FormField(
            title: field.label,
            note: field.requirementNote,
            count: FeedbackLimits.count(text),
            limit: field.limit,
            problem: problem
        ) {
            CommittingTextEditor(text: $text, accessibilityLabel: field.label)
                .padding(4)
                .frame(minHeight: 64, maxHeight: 160)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 5))
                .overlay {
                    RoundedRectangle(cornerRadius: 5).stroke(Color(nsColor: .separatorColor))
                }
                .errorOutline(problem != nil)
        }
    }
}

/// 起きる頻度（選ぶ項目）
struct FrequencyPicker: View {
    @Binding var selection: Frequency?
    let problem: FieldProblem?

    private let field = FeedbackField.frequency

    var body: some View {
        FormField(title: field.label, note: field.requirementNote, problem: problem) {
            Picker(field.label, selection: $selection) {
                ForEach(Frequency.allCases, id: \.self) { frequency in
                    Text(frequency.label).tag(Optional(frequency))
                }
            }
            .pickerStyle(.radioGroup)
            .horizontalRadioGroupLayout()
            .labelsHidden()
        }
    }
}
