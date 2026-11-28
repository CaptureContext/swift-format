//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift.org open source project
//
// Copyright (c) 2014 - 2025 Apple Inc. and the Swift project authors
// Licensed under Apache License v2.0 with Runtime Library Exception
//
// See https://swift.org/LICENSE.txt for license information
// See https://swift.org/CONTRIBUTORS.txt for the list of Swift project authors
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// Block comments should be avoided in favor of line comments.
///
/// Lint: If a block comment appears, a lint error is raised.
///
/// Format (CaptureContext fork, without the pretty-printer): A block comment that is the only
/// thing on its lines becomes line comments at its indentation, and a one-line block comment that
/// ends a line of code becomes a trailing `//` comment. A block comment with code after it on its
/// line, or one holding another `/*`, is reported but not moved.
@_spi(Rules)
public final class NoBlockComments: SyntaxFormatRule {
  public override func visit(_ node: SourceFileSyntax) -> SourceFileSyntax {
    let edits: LayoutEdits = .init(for: node)
    let rewrites: Bool = isRewriting && !context.configuration.usePrettyPrinter

    for token in node.tokens(viewMode: .sourceAccurate) {
      let leading: [TriviaPiece] = token.leadingTrivia.pieces
      var newLeading: [TriviaPiece] = []
      var leadingChanged: Bool = false

      for (index, piece) in leading.enumerated() {
        guard case .blockComment(let text) = piece else {
          newLeading.append(piece)
          continue
        }

        diagnose(.avoidBlockComment, on: token, anchor: .leadingTrivia(index))

        let isFirstTokenOfFile: Bool = token.previousToken(viewMode: .sourceAccurate) == nil
        let before: ArraySlice<TriviaPiece> = leading[..<index]
        let lineStart: Int? = before.lastIndex(where: \.isLineBreak)
        let startsLine: Bool = (lineStart != nil || isFirstTokenOfFile)
          && before[((lineStart ?? -1) + 1)...].allSatisfy(\.isSpaceOrTab)
        let after: ArraySlice<TriviaPiece> = leading[(index + 1)...]
        let endsLine: Bool = after.prefix { !$0.isLineBreak }.allSatisfy(\.isSpaceOrTab) && after.contains(where: \.isLineBreak)

        guard
          rewrites,
          startsLine,
          endsLine,
          let lines = Self.lineComments(fromBlock: text)
        else {
          newLeading.append(piece)
          continue
        }

        let indentation: [TriviaPiece] = Array(before[((lineStart ?? -1) + 1)...])
        for (number, line) in lines.enumerated() {
          if number > 0 { newLeading.append(edits.lineBreak); newLeading.append(contentsOf: indentation) }
          newLeading.append(.lineComment(line))
        }
        leadingChanged = true
      }

      if leadingChanged { edits.setLeadingTrivia(Trivia(pieces: newLeading), of: token) }

      let trailing: [TriviaPiece] = token.trailingTrivia.pieces
      var newTrailing: [TriviaPiece] = trailing
      var trailingChanged: Bool = false

      for (index, piece) in trailing.enumerated() {
        guard case .blockComment(let text) = piece else { continue }

        diagnose(.avoidBlockComment, on: token, anchor: .trailingTrivia(index))

        let next: TokenSyntax? = token.nextToken(viewMode: .sourceAccurate)
        let nextStartsLine: Bool = next.map { $0.leadingTrivia.first?.isLineBreak ?? ($0.tokenKind == .endOfFile) } ?? true
        let endsLine: Bool = trailing[(index + 1)...].allSatisfy(\.isSpaceOrTab) && nextStartsLine

        guard
          rewrites,
          endsLine,
          let lines = Self.lineComments(fromBlock: text),
          lines.count == 1
        else { continue }

        newTrailing = Array(trailing[..<index]) + [.lineComment(lines[0])]
        trailingChanged = true
      }

      if trailingChanged { edits.setTrailingTrivia(Trivia(pieces: newTrailing), of: token) }
    }

    return rewrites ? edits.apply(to: node) : node
  }

  /// The block comment's text as line comments, `// line` each, without the `/*` and `*/` lines
  /// when they hold nothing else and without the indentation the lines share. Nil for a comment
  /// holding another `/*`.
  internal static func lineComments(fromBlock text: String) -> [String]? {
    guard text.hasPrefix("/*"), text.hasSuffix("*/"), text.count >= 4 else { return nil }

    let inner: Substring = text.dropFirst(2).dropLast(2)
    guard !inner.contains("/*"), !inner.contains("*/") else { return nil }

    var lines: [Substring] = inner.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
    let isBlank: (Substring) -> Bool = { $0.allSatisfy { $0 == " " || $0 == "\t" } }

    if let first = lines.first, isBlank(first) { lines.removeFirst() }
    if let last = lines.last, isBlank(last) { lines.removeLast() }

    // A first line that shares the `/*` line keeps its own text; the others lose what they share.
    let sharesOpeningLine: Bool = !(inner.first?.isNewline ?? false) && !(inner.split(whereSeparator: \.isNewline).first.map(isBlank) ?? true)
    let rest: ArraySlice<Substring> = sharesOpeningLine ? lines.dropFirst() : lines[...]

    // ` * ` prefixes on every line go, as in a Javadoc-style block.
    let starred: Bool = !rest.isEmpty && rest.allSatisfy { line in
      let trimmed: Substring = line.drop { $0 == " " || $0 == "\t" }
      return trimmed == "*" || trimmed.hasPrefix("* ")
    }

    let shared: Int = rest.filter { !isBlank($0) }.map { line in line.prefix { $0 == " " || $0 == "\t" }.count }.min() ?? 0

    let texts: [Substring] = lines.enumerated().map { number, line in
      if sharesOpeningLine, number == 0 { return line.drop { $0 == " " || $0 == "\t" } }
      if starred {
        let trimmed: Substring = line.drop { $0 == " " || $0 == "\t" }.dropFirst()
        return trimmed.first == " " ? trimmed.dropFirst() : trimmed
      }
      return isBlank(line) ? "" : line.dropFirst(shared)
    }

    return texts.map { line in
      let content: String = String(String(line.reversed().drop { $0 == " " || $0 == "\t" }).reversed())
      return content.isEmpty ? "//" : "// " + content
    }
  }
}

extension Finding.Message {
  fileprivate static let avoidBlockComment: Finding.Message =
    "replace this block comment with line comments"
}
