import SwiftUI

struct FindBarView: View {
  @Bindable var document: DocumentModel
  @FocusState private var isFocused: Bool

  var body: some View {
    HStack(spacing: 6) {
      Image(systemName: "magnifyingglass")
        .font(.system(size: 12))
        .foregroundStyle(.secondary)

      TextField("Find…", text: $document.findQuery)
        .textFieldStyle(.plain)
        .font(.system(size: 12.5))
        .frame(width: 170)
        .focused($isFocused)
        .onSubmit {
          document.triggerFindNext()
        }
        .onChange(of: document.findQuery) { _, newValue in
          if newValue.isEmpty {
            document.clearFindHighlights()
          } else {
            document.triggerFindNext()
          }
        }

      if !document.findQuery.isEmpty {
        Text("\(document.findMatchCurrent) / \(document.findMatchTotal)")
          .font(.system(size: 10.5, weight: .medium, design: .monospaced))
          .foregroundStyle(document.findMatchTotal > 0 ? Color.secondary : Color.orange)
          .frame(minWidth: 38, alignment: .trailing)
      }

      Button {
        document.triggerFindPrevious()
      } label: {
        Image(systemName: "chevron.up")
          .font(.system(size: 11, weight: .medium))
      }
      .buttonStyle(.borderless)
      .help("Previous Match (⇧Return)")

      Button {
        document.triggerFindNext()
      } label: {
        Image(systemName: "chevron.down")
          .font(.system(size: 11, weight: .medium))
      }
      .buttonStyle(.borderless)
      .help("Next Match (Return)")

      Divider()
        .frame(height: 14)

      Button {
        document.closeFindBar()
      } label: {
        Image(systemName: "xmark")
          .font(.system(size: 10.5, weight: .semibold))
          .foregroundStyle(.secondary)
      }
      .buttonStyle(.borderless)
      .keyboardShortcut(.cancelAction)
    }
    .padding(.horizontal, 10)
    .padding(.vertical, 6)
    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: 10, style: .continuous)
        .strokeBorder(Color.primary.opacity(0.1), lineWidth: 1)
    )
    .shadow(color: .black.opacity(0.12), radius: 10, y: 4)
    .onAppear {
      isFocused = true
    }
  }
}
