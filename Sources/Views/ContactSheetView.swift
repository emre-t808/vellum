import SwiftUI

struct ContactSheetView: View {
  let directory: URL
  let onOpenFile: (URL) -> Void
  let onBatchExport: ([URL]) -> Void
  let onClose: () -> Void

  @State private var summaries: [FolderDocumentSummary] = []
  @State private var isLoading = true
  @State private var searchText = ""
  @State private var selectedCategory = "All"
  @State private var selectedURLs: Set<URL> = []

  private let categories = ["All", "Markdown", "Diagrams", "Data", "HTML"]

  private var filtered: [FolderDocumentSummary] {
    summaries.filter { item in
      let matchesCat = selectedCategory == "All" || item.kind.filterCategory == selectedCategory
      let q = searchText.trimmingCharacters(in: .whitespaces).lowercased()
      let matchesSearch = q.isEmpty
        || item.title.lowercased().contains(q)
        || item.url.lastPathComponent.lowercased().contains(q)
        || item.snippet.lowercased().contains(q)
        || item.tags.contains(where: { $0.lowercased().contains(q) })
      return matchesCat && matchesSearch
    }
  }

  private let columns = [
    GridItem(.adaptive(minimum: 220, maximum: 300), spacing: 14),
  ]

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 12) {
        VStack(alignment: .leading, spacing: 2) {
          Text(directory.lastPathComponent)
            .font(.system(size: 16, weight: .semibold))
          Text("\(filtered.count) of \(summaries.count) supported files")
            .font(.system(size: 11.5))
            .foregroundStyle(.secondary)
        }

        Spacer()

        TextField("Search folder…", text: $searchText)
          .textFieldStyle(.roundedBorder)
          .frame(width: 200)

        if !selectedURLs.isEmpty {
          Button("Export \(selectedURLs.count)…") {
            onBatchExport(Array(selectedURLs))
          }
          .buttonStyle(.borderedProminent)
          .controlSize(.small)
        } else if !filtered.isEmpty {
          Button("Batch Export…") {
            onBatchExport(filtered.map(\.url))
          }
          .buttonStyle(.bordered)
          .controlSize(.small)
        }

        Button("Done", action: onClose)
          .buttonStyle(.bordered)
          .controlSize(.small)
      }
      .padding(.horizontal, 20)
      .padding(.vertical, 12)
      .background(Color(nsColor: .controlBackgroundColor).opacity(0.6))

      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 6) {
          ForEach(categories, id: \.self) { cat in
            Button {
              selectedCategory = cat
            } label: {
              Text(cat)
                .font(.system(size: 11.5, weight: selectedCategory == cat ? .semibold : .regular))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(
                  selectedCategory == cat ? Color.accentColor.opacity(0.15) : Color.secondary.opacity(0.08),
                  in: Capsule()
                )
                .foregroundStyle(selectedCategory == cat ? Color.accentColor : Color.primary)
            }
            .buttonStyle(.plain)
          }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
      }
      .overlay(alignment: .bottom) { Divider() }

      if isLoading {
        Spacer()
        ProgressView("Scanning folder…")
        Spacer()
      } else if filtered.isEmpty {
        Spacer()
        VStack(spacing: 8) {
          Image(systemName: "folder")
            .font(.system(size: 28, weight: .light))
            .foregroundStyle(.tertiary)
          Text("No matching supported files")
            .foregroundStyle(.secondary)
        }
        Spacer()
      } else {
        ScrollView {
          LazyVGrid(columns: columns, spacing: 14) {
            ForEach(filtered) { item in
              ContactCardView(
                summary: item,
                isSelected: selectedURLs.contains(item.url),
                onToggleSelect: {
                  if selectedURLs.contains(item.url) {
                    selectedURLs.remove(item.url)
                  } else {
                    selectedURLs.insert(item.url)
                  }
                },
                onOpen: { onOpenFile(item.url) }
              )
            }
          }
          .padding(20)
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Color(nsColor: .textBackgroundColor))
    .task(id: directory) {
      isLoading = true
      summaries = await FolderNavigator.summarize(directory: directory)
      isLoading = false
    }
  }
}

private struct ContactCardView: View {
  let summary: FolderDocumentSummary
  let isSelected: Bool
  let onToggleSelect: () -> Void
  let onOpen: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        KindBadgeView(kind: summary.kind)
        Spacer()
        Button(action: onToggleSelect) {
          Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
            .font(.system(size: 14))
            .foregroundStyle(isSelected ? Color.accentColor : Color.secondary.opacity(0.6))
        }
        .buttonStyle(.plain)
      }

      Text(summary.title)
        .font(.system(size: 13.5, weight: .semibold))
        .lineLimit(2)
        .foregroundStyle(.primary)

      if !summary.snippet.isEmpty {
        Text(summary.snippet)
          .font(.system(size: 11.5))
          .foregroundStyle(.secondary)
          .lineLimit(3)
      }

      if !summary.tags.isEmpty {
        HStack(spacing: 4) {
          ForEach(summary.tags.prefix(3), id: \.self) { tag in
            Text("#\(tag)")
              .font(.system(size: 10))
              .foregroundStyle(.tertiary)
          }
        }
      }

      Spacer(minLength: 4)

      HStack {
        Text(summary.url.lastPathComponent)
          .font(.system(size: 10.5, design: .monospaced))
          .foregroundStyle(.tertiary)
          .lineLimit(1)
        Spacer()
        if let mins = summary.readingMinutes {
          Text("\(mins)m")
            .font(.system(size: 10))
            .foregroundStyle(.tertiary)
        }
        Text(summary.formattedSize)
          .font(.system(size: 10))
          .foregroundStyle(.tertiary)
      }
    }
    .padding(12)
    .frame(minHeight: 148, alignment: .topLeading)
    .background(Color(nsColor: .controlBackgroundColor).opacity(0.55), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: 10, style: .continuous)
        .strokeBorder(isSelected ? Color.accentColor : Color.primary.opacity(0.08), lineWidth: isSelected ? 1.5 : 1)
    )
    .contentShape(Rectangle())
    .onTapGesture(perform: onOpen)
  }
}
