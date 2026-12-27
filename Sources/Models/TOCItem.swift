import Foundation

struct TOCItem: Identifiable, Hashable, Sendable {
  let id: String
  let level: Int
  let title: String
}
