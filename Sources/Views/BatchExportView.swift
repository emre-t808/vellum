import AppKit
import SwiftUI

struct BatchExportView: View {
  let urls: [URL]
  let isDarkMode: Bool
  let onDismiss: () -> Void

  @State private var format: BatchExportFormat = .portableHTML
  @State private var outputDir: URL?
  @State private var isExporting = false
  @State private var current = 0
  @State private var total = 0
  @State private var currentFile = ""
  @State private var finishedMessage: String?
  @State private var errorMessage: String?

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      Text("Batch Export")
        .font(.system(size: 18, weight: .semibold))

      Text("\(urls.count) file(s) queued for export.")
        .font(.system(size: 12.5))
        .foregroundStyle(.secondary)

      Picker("Format", selection: $format) {
        ForEach(BatchExportFormat.allCases) { f in
          Text(f.label).tag(f)
        }
      }
      .pickerStyle(.radioGroup)
      .disabled(isExporting)

      HStack {
        Text(outputDir?.path ?? "No output folder selected")
          .font(.system(size: 11.5, design: .monospaced))
          .foregroundStyle(outputDir == nil ? .tertiary : .secondary)
          .lineLimit(1)
          .truncationMode(.middle)
        Spacer()
        Button("Choose Folder…") {
          let panel = NSOpenPanel()
          panel.canChooseFiles = false
          panel.canChooseDirectories = true
          panel.canCreateDirectories = true
          if panel.runModal() == .OK {
            outputDir = panel.url
          }
        }
        .disabled(isExporting)
      }

      if isExporting {
        VStack(alignment: .leading, spacing: 6) {
          ProgressView(value: Double(current), total: Double(max(1, total)))
          Text("Exporting \(current) / \(total): \(currentFile)")
            .font(.system(size: 11.5))
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
      }

      if let finishedMessage {
        HStack {
          Image(systemName: "checkmark.circle.fill")
            .foregroundStyle(.green)
          Text(finishedMessage)
            .font(.system(size: 12.5))
          Spacer()
          if let outputDir {
            Button("Reveal in Finder") {
              NSWorkspace.shared.open(outputDir)
            }
          }
        }
      }

      if let errorMessage {
        Text(errorMessage)
          .font(.system(size: 12))
          .foregroundStyle(.red)
      }

      HStack {
        Spacer()
        Button(finishedMessage == nil ? "Cancel" : "Done", action: onDismiss)
          .keyboardShortcut(.cancelAction)
        Button("Export") {
          startExport()
        }
        .buttonStyle(.borderedProminent)
        .disabled(outputDir == nil || isExporting)
      }
    }
    .padding(24)
    .frame(width: 460)
  }

  private func startExport() {
    guard let outputDir else { return }
    isExporting = true
    finishedMessage = nil
    errorMessage = nil
    current = 0
    total = urls.count

    Task { @MainActor in
      do {
        let count = try await BatchExporter.export(
          urls: urls,
          format: format,
          outputDirectory: outputDir,
          isDarkMode: isDarkMode
        ) { c, t, name in
          current = c
          total = t
          currentFile = name
        }
        isExporting = false
        finishedMessage = "Exported \(count) artifact(s)."
      } catch {
        isExporting = false
        errorMessage = error.localizedDescription
      }
    }
  }
}
