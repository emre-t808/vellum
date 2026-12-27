import SwiftUI

struct SourceCodeView: View {
  let text: String
  var onSave: ((String) -> Void)?

  @State private var isEditing = false
  @State private var draft = ""

  private var lines: [String] {
    (isEditing ? draft : text).components(separatedBy: "\n")
  }

  private var hasChanges: Bool {
    isEditing && draft != text
  }

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 10) {
        Text(isEditing ? "Editing Source" : "Source View")
          .font(.system(size: 11.5, weight: .semibold))
          .foregroundStyle(.secondary)
        if hasChanges {
          Circle()
            .fill(Color.orange)
            .frame(width: 6, height: 6)
            .help("Unsaved changes")
        }
        Text("\(lines.count) lines")
          .font(.system(size: 11, design: .monospaced))
          .foregroundStyle(.tertiary)
        Spacer()
        if isEditing {
          Button("Cancel") {
            isEditing = false
            draft = text
          }
          .buttonStyle(.bordered)
          .controlSize(.small)

          Button("Save") {
            onSave?(draft)
            isEditing = false
          }
          .buttonStyle(.borderedProminent)
          .controlSize(.small)
          .keyboardShortcut("s", modifiers: .command)
          .disabled(!hasChanges)
        } else if onSave != nil {
          Button("Edit") {
            draft = text
            isEditing = true
          }
          .buttonStyle(.bordered)
          .controlSize(.small)
        }
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 8)
      .background(Color(nsColor: .controlBackgroundColor).opacity(0.6))
      .overlay(alignment: .bottom) { Divider() }

      if isEditing {
        TextEditor(text: $draft)
          .font(.system(size: 13, design: .monospaced))
          .padding(12)
      } else {
        ScrollView([.vertical, .horizontal]) {
          HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .trailing, spacing: 4) {
              ForEach(Array(lines.indices), id: \.self) { i in
                Text("\(i + 1)")
                  .font(.system(size: 12, design: .monospaced))
                  .foregroundStyle(.tertiary)
              }
            }
            .padding(.leading, 18)

            VStack(alignment: .leading, spacing: 4) {
              ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text(line.isEmpty ? " " : line)
                  .font(.system(size: 13, design: .monospaced))
                  .textSelection(.enabled)
              }
            }
            .padding(.trailing, 32)
          }
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.vertical, 20)
        }
        .background(Color(nsColor: .textBackgroundColor))
      }
    }
    .onChange(of: text) { _, newValue in
      if !isEditing { draft = newValue }
    }
  }
}
