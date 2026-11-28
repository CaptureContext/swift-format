//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format. Ported from the arx-browser StyleChecker.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// Leave a blank line before a comment that starts a block of comments, unless it opens a scope
/// or continues an expression.
///
/// Guide: comment-spacing (arx-browser swift-style runtime-practices › Comments).
///
/// ```swift
/// // ❌
/// let value: Int
/// /// Explains the next one.
/// let other: Int
/// ```
///
/// A comment that starts a block of comments, a documentation comment included, stands off from
/// the code above it. The first line of a scope, a line that continues an expression, an attribute
/// and a compiler directive are exempt.
///
/// Lint: Reports the comment line. Not yet a format rule: it reads lines, and its exemptions are
/// written as line prefixes and suffixes rather than syntax.
@_spi(Rules)
public final class CommentSpacing: SyntaxLintRule {
	public override class var ruleName: String { "comment-spacing" }

	internal static let summary: String = "Leave a blank line before a comment that starts a block of comments, unless it opens a scope or continues an expression."

	private static let continuing: [Character] = ["{", "(", "[", ",", ":", "+", "-", "*", "/", "&", "|", "=", ".", "<", "\\"]

	public override func visit(_ node: SourceFileSyntax) -> SyntaxVisitorContinueKind {
		let file: SourceLines = .init(node)
		guard file.lines.count > 1 else { return .skipChildren }

		for line in 2...file.lines.count {
			guard !file.protectedLines.contains(line), !file.protectedLines.contains(line - 1) else { continue }

			let current: Substring = file.text(ofLine: line).map { $0.drop { $0.isWhitespace } } ?? ""
			guard current.hasPrefix("//") else { continue }

			let previous: Substring = file.text(ofLine: line - 1).map { $0.drop { $0.isWhitespace } } ?? ""
			guard
				!previous.isEmpty,
				!previous.hasPrefix("//"),
				!previous.hasPrefix("@"),
				!previous.hasPrefix("#"),
				!previous.hasPrefix("*/"),
				let last = previous.last,
				!Self.continuing.contains(last),
				!previous.hasSuffix("->")
			else { continue }

			diagnose("\(Self.summary)", line: line, column: 1, in: node, lines: file)
		}

		return .skipChildren
	}
}
