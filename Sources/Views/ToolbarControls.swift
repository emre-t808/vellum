import SwiftUI

struct KindBadgeView: View {
  let kind: DocumentKind

  var body: some View {
    Text(kind.badgeLabel)
      .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
      .foregroundStyle(.secondary)
      .padding(.horizontal, 7)
      .padding(.vertical, 3)
      .background(Color.secondary.opacity(0.12), in: Capsule())
  }
}
