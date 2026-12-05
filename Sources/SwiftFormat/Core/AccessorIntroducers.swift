//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

extension CodeBlockItemListSyntax {
  /// The names that open an accessor when they start a computed property's braces.
  static let accessorIntroducers: Set<String> = [
    "get", "set", "willSet", "didSet", "init",
    "_read", "_modify", "read", "modify",
    "unsafeAddress", "unsafeMutableAddress",
  ]

  /// Whether these statements can't be a computed property's implicit getter, because they start
  /// with a name the parser takes for an accessor: `{ set.count }` declares a setter, so a
  /// getter reading a property named `set` keeps its `get { … }` or its `self.`.
  var startsWithAccessorIntroducer: Bool {
    guard let first = firstToken(viewMode: .sourceAccurate) else { return false }
    return Self.accessorIntroducers.contains(first.text)
  }
}
