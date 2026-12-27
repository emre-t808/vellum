import Foundation
import QuickLookUI
import UniformTypeIdentifiers

final class PreviewProvider: QLPreviewProvider, QLPreviewingController {
  func providePreview(for request: QLFilePreviewRequest) async throws -> QLPreviewReply {
    let url = request.fileURL
    let data = try Data(contentsOf: url)
    let text = String(data: data, encoding: .utf8)
      ?? String(data: data, encoding: .isoLatin1)
      ?? ""
    let kind = DocumentKind.detect(url: url, content: text)
    let html = await QuickLookHTMLBuilder.buildDocument(
      text: text,
      kind: kind,
      title: url.lastPathComponent
    )
    let htmlData = Data(html.utf8)

    return QLPreviewReply(
      dataOfContentType: .html,
      contentSize: CGSize(width: 920, height: 760)
    ) { _ in
      htmlData
    }
  }
}
