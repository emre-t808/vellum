import SwiftUI

struct WelcomeView: View {
  let isTargeted: Bool
  let recentFiles: [URL]
  let onOpenFile: () -> Void
  let onRenderClipboard: () -> Void
  let onOpenURL: (URL) -> Void
  let onOpenShowcase: () -> Void

  var body: some View {
    VStack(spacing: 0) {
      Spacer()

      VStack(spacing: 18) {
        ZStack {
          RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(isTargeted ? Color.accentColor.opacity(0.12) : Color.secondary.opacity(0.07))
            .frame(width: 72, height: 72)
          RoundedRectangle(cornerRadius: 20, style: .continuous)
            .strokeBorder(
              isTargeted ? Color.accentColor : Color.secondary.opacity(0.18),
              style: StrokeStyle(lineWidth: isTargeted ? 2 : 1, dash: isTargeted ? [6, 4] : [])
            )
            .frame(width: 72, height: 72)
          Image(systemName: isTargeted ? "arrow.down.doc" : "doc.richtext")
            .font(.system(size: 28, weight: .light))
            .foregroundStyle(isTargeted ? Color.accentColor : Color.primary.opacity(0.72))
        }

        VStack(spacing: 6) {
          Text("Drop a file to render")
            .font(.system(size: 20, weight: .semibold))
            .tracking(-0.3)

          Text("Markdown · LaTeX · Diagrams · Notebooks · Data")
            .font(.system(size: 13))
            .foregroundStyle(.secondary)
        }

        HStack(spacing: 12) {
          Button("Open File…", action: onOpenFile)
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut("o", modifiers: .command)

          Button("Open Showcase", action: onOpenShowcase)
            .buttonStyle(.bordered)
            .controlSize(.large)

          Button("Render Clipboard", action: onRenderClipboard)
            .buttonStyle(.bordered)
            .controlSize(.large)
        }
        .padding(.top, 4)

        if !recentFiles.isEmpty {
          VStack(alignment: .leading, spacing: 6) {
            Text("RECENT")
              .font(.system(size: 10.5, weight: .semibold))
              .tracking(0.6)
              .foregroundStyle(.tertiary)
              .padding(.leading, 8)
              .padding(.bottom, 2)

            ForEach(recentFiles.prefix(5), id: \.self) { url in
              Button {
                onOpenURL(url)
              } label: {
                HStack(spacing: 8) {
                  Image(systemName: DocumentKind.detect(url: url).symbolName)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .frame(width: 16)
                  Text(url.lastPathComponent)
                    .font(.system(size: 12.5))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                  Spacer()
                  Text(DocumentKind.detect(url: url).badgeLabel)
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .contentShape(Rectangle())
              }
              .buttonStyle(.plain)
            }
          }
          .frame(maxWidth: 320)
          .padding(.top, 20)
        }
      }
      .padding(40)

      Spacer()
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Color(nsColor: .textBackgroundColor))
  }
}
