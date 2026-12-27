import SwiftUI

struct OutlineSidebar: View {
  let items: [TOCItem]
  let onSelect: (String) -> Void

  var body: some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 2) {
        Text("OUTLINE")
          .font(.system(size: 10.5, weight: .semibold))
          .tracking(0.6)
          .foregroundStyle(.tertiary)
          .padding(.horizontal, 12)
          .padding(.top, 12)
          .padding(.bottom, 6)

        ForEach(items) { item in
          Button {
            onSelect(item.id)
          } label: {
            Text(item.title)
              .font(.system(size: item.level <= 2 ? 12.5 : 12, weight: item.level == 1 ? .semibold : .regular))
              .foregroundStyle(item.level <= 2 ? .primary : .secondary)
              .lineLimit(1)
              .truncationMode(.tail)
              .frame(maxWidth: .infinity, alignment: .leading)
              .padding(.leading, CGFloat(max(0, item.level - 1)) * 12 + 12)
              .padding(.trailing, 10)
              .padding(.vertical, 5)
              .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
        }
      }
      .padding(.bottom, 16)
    }
    .frame(width: 220)
    .background(Color(nsColor: .controlBackgroundColor).opacity(0.65))
    .overlay(alignment: .trailing) {
      Divider()
    }
  }
}
