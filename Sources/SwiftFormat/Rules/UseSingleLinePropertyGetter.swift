//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift.org open source project
//
// Copyright (c) 2014 - 2019 Apple Inc. and the Swift project authors
// Licensed under Apache License v2.0 with Runtime Library Exception
//
// See https://swift.org/LICENSE.txt for license information
// See https://swift.org/CONTRIBUTORS.txt for the list of Swift project authors
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// Read-only computed properties must use implicit `get` blocks.
///
/// Lint: Read-only computed properties with explicit `get` blocks yield a lint error.
///
/// Format: Explicit `get` blocks are rendered implicit by removing the `get`.
@_spi(Rules)
public final class UseSingleLinePropertyGetter: SyntaxFormatRule {

  /// CaptureContext fork: a subscript's `get` block goes the same way (read-only-properties).
  public override func visit(_ node: SubscriptDeclSyntax) -> DeclSyntax {
    guard
      !context.configuration.usePrettyPrinter,
      let block = node.accessorBlock,
      let rewritten = rewriteWithoutPrinter(block)
    else { return DeclSyntax(node) }

    var result = node
    result.accessorBlock = rewritten
    return DeclSyntax(result)
  }

  public override func visit(_ node: PatternBindingSyntax) -> PatternBindingSyntax {
    if !context.configuration.usePrettyPrinter {
      guard let block = node.accessorBlock, let rewritten = rewriteWithoutPrinter(block) else { return node }
      var result = node
      result.accessorBlock = rewritten
      return result
    }

    guard
      let accessorBlock = node.accessorBlock,
      shouldFormat(accessorBlock),
      case .accessors(let accessors) = accessorBlock.accessors,
      let acc = accessors.first,
      let body = acc.body,
      accessors.count == 1,
      acc.accessorSpecifier.tokenKind == .keyword(.get),
      acc.attributes.isEmpty,
      acc.modifiers.isEmpty,
      acc.effectSpecifiers == nil,
      // CaptureContext fork: `{ set.count }` would declare a setter.
      !body.statements.startsWithAccessorIntroducer
    else { return node }

    diagnose(.removeExtraneousGetBlock, on: acc)

    var result = node
    result.accessorBlock?.accessors = .getter(body.statements.trimmed)

    var triviaBeforeStatements = Trivia()
    if let accessorPrecedingTrivia = node.accessorBlock?.accessors.allPrecedingTrivia {
      triviaBeforeStatements += accessorPrecedingTrivia
    }
    if acc.accessorSpecifier.trailingTrivia.hasAnyComments {
      triviaBeforeStatements += acc.accessorSpecifier.trailingTrivia
      triviaBeforeStatements += .newline
    }
    triviaBeforeStatements += body.statements.allPrecedingTrivia
    result.accessorBlock?.leftBrace.trailingTrivia =
      triviaBeforeStatements.trimmingSuperfluousNewlines(fromClosingBrace: false).0

    var triviaAfterStatements = body.statements.allFollowingTrivia
    if let accessorsFollowingTrivia = node.accessorBlock?.accessors.allFollowingTrivia {
      triviaAfterStatements += accessorsFollowingTrivia
    }
    result.accessorBlock?.accessors.trailingTrivia =
      triviaAfterStatements.trimmingSuperfluousNewlines(fromClosingBrace: true).0
    result.accessorBlock?.rightBrace.leadingTrivia = []
    return result
  }
}

// MARK: - Without the pretty-printer

extension UseSingleLinePropertyGetter {
  /// CaptureContext fork: the block without `get`, laid out as the printer would have: on the
  /// declaration's line when its only statement is one line and the line fits the preferred line
  /// limit, otherwise one statement per line, one level in. Nil when the block isn't a lone plain
  /// `get`, or when its body starts with an accessor's name (`get { set.count }`), which can't be
  /// an implicit getter. A block holding a comment is reported but not moved.
  fileprivate func rewriteWithoutPrinter(_ block: AccessorBlockSyntax) -> AccessorBlockSyntax? {
    guard
      shouldFormat(block),
      case .accessors(let accessors) = block.accessors,
      accessors.count == 1,
      let accessor = accessors.first,
      let body = accessor.body,
      accessor.accessorSpecifier.tokenKind == .keyword(.get),
      accessor.attributes.isEmpty,
      accessor.modifiers.isEmpty,
      accessor.effectSpecifiers == nil,
      // `{ set.count }` would declare a setter.
      !body.statements.startsWithAccessorIntroducer
    else { return nil }

    diagnose(.removeExtraneousGetBlock, on: accessor)

    let holdsComment: Bool = block.tokens(viewMode: .sourceAccurate).contains { token in
      let isOuterBrace: Bool = token.id == block.leftBrace.id
      return (!isOuterBrace && token.leadingTrivia.hasAnyComments) || (token.id != block.rightBrace.id && token.trailingTrivia.hasAnyComments)
    }
    guard
      !holdsComment,
      !body.statements.isEmpty,
      let firstStatementToken = body.statements.firstToken(viewMode: .sourceAccurate),
      let lastStatementToken = body.statements.lastToken(viewMode: .sourceAccurate)
    else { return nil }

    let edits: LayoutEdits = .init(for: block.root)
    let lineIndentation: String = block.leftBrace.lineIndentation
    let statementText: String = body.statements.trimmedDescription
    let measure: LineMeasure = context.lineMeasure

    let fitsOnOneLine: Bool = {
      guard
        body.statements.count == 1,
        !statementText.contains(where: \.isNewline),
        let prefix = block.leftBrace.firstTokenOnLine.singleLineText(through: block.leftBrace)
      else { return false }
      // `prefix { statement }`
      return measure.fits(length: prefix.count + 1 + statementText.count + 2, indentation: lineIndentation)
    }()

    var result: AccessorBlockSyntax = block

    if fitsOnOneLine {
      edits.setLeadingTrivia([], of: firstStatementToken)
      edits.setTrailingTrivia(.space, of: lastStatementToken)
      result.leftBrace.trailingTrivia = .space
      result.rightBrace.leadingTrivia = []
    } else {
      let inner: String = lineIndentation + context.indentationUnit

      for statement in body.statements {
        guard
          let first = statement.firstToken(viewMode: .sourceAccurate),
          let last = statement.lastToken(viewMode: .sourceAccurate)
        else { continue }

        let written: String = first.startsLine ? first.lineIndentation : lineIndentation + context.indentationUnit + context.indentationUnit
        edits.setLeadingTrivia(edits.newLine(indentation: inner), of: first)
        edits.shiftContinuationLines(of: statement, from: written, to: inner)
        edits.setTrailingTrivia(last.trailingTrivia.withoutTrailingWhitespace, of: last)
      }

      result.leftBrace.trailingTrivia = block.leftBrace.trailingTrivia.withoutTrailingWhitespace
      result.rightBrace.leadingTrivia = edits.newLine(indentation: lineIndentation)
    }

    result.accessors = .getter(edits.apply(to: body.statements))
    return result
  }
}

extension Finding.Message {
  fileprivate static let removeExtraneousGetBlock: Finding.Message =
    "remove 'get {...}' around the accessor and move its body directly into the computed property"
}
