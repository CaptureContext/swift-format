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
/// A section mark (`// MARK:`) stands off from the code below it too, so it reads as the start of
/// a section rather than the description of one declaration. Only a closing brace may follow it
/// directly.
///
/// Directive comments (`// format:…`, `// swift-format-ignore…`) don't count as comments: none is
/// reported, and lines are judged as if they weren't there, so a comment under a directive is
/// measured against the code above the directive. A directive written after code on its line is
/// left out of that line too.
///
/// Format: Adds the blank line: above the comment, or above the directives right over it, and
/// below a section mark. `autofix:false` (see `Autofix`) keeps the warning and leaves the lines.
///
/// Lint: Reports the comment line. The rule reads lines, and its exemptions are written as line
/// prefixes and suffixes rather than syntax.
@_spi(Rules)
public final class CommentSpacing: SyntaxFormatRule {
	public override class var ruleName: String { "comment-spacing" }

	public static let summary: String = "Leave a blank line before a comment that starts a block of comments, unless it opens a scope or continues an expression."

	private static let continuing: [Character] = ["{", "(", "[", ",", ":", "+", "-", "*", "/", "&", "|", "=", ".", "<", "\\"]

	public override func visit(_ node: SourceFileSyntax) -> SourceFileSyntax {
		let file: SourceLines = .init(node)
		guard file.lines.count > 1 else { return node }

		// Lines that get a blank line above them.
		var blankAbove: Set<Int> = []

		for line in 2...file.lines.count {
			guard !file.protectedLines.contains(line) else { continue }

			let current: Substring = file.text(ofLine: line).map { $0.drop { $0.isWhitespace } } ?? ""
			guard current.hasPrefix("//"), !Self.isDirective(current) else { continue }

			if Self.isSectionMark(current), line < file.lines.count, !file.protectedLines.contains(line + 1) {
				let next: Substring = file.text(ofLine: line + 1).map { $0.drop { $0.isWhitespace } } ?? ""
				if !next.isEmpty, !next.hasPrefix("}") {
					diagnose("\(Self.markSummary)", line: line, column: 1, in: node, lines: file)
					blankAbove.insert(line + 1)
				}
			}

			// The line above, skipping directive lines.
			var above: Int = line - 1
			while above >= 1, Self.isDirective(file.text(ofLine: above).map { $0.drop { $0.isWhitespace } } ?? "") {
				above -= 1
			}
			guard above >= 1, !file.protectedLines.contains(above) else { continue }

			let previous: Substring = Self.withoutTrailingDirective(file.text(ofLine: above).map { $0.drop { $0.isWhitespace } } ?? "")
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
			// Above the directives right over the comment: the check reads past them.
			blankAbove.insert(above + 1)
		}

		guard isRewriting, !blankAbove.isEmpty else { return node }
		return BlankLineInserter(rule: self, lines: file, blankAbove: blankAbove).rewrite(node).as(SourceFileSyntax.self) ?? node
	}

	public static let markSummary: String = "Leave a blank line after a section mark."

	/// A `// MARK:` comment, the line's text from `//`.
	internal static func isSectionMark(_ text: Substring) -> Bool {
		guard text.hasPrefix("//"), !text.hasPrefix("///") else { return false }
		return text.dropFirst(2).drop { $0 == " " }.hasPrefix("MARK:")
	}

	/// A `// format:` or `// swift-format-ignore` comment, the line's text from `//`.
	internal static func isDirective(_ text: Substring) -> Bool {
		guard text.hasPrefix("//"), !text.hasPrefix("///") else { return false }
		let body: Substring = text.dropFirst(2).drop { $0.isWhitespace }
		return body.hasPrefix("format:") || body.hasPrefix("swift-format-ignore")
	}

	/// The line without a directive comment after its code: `run() // format:disable:this x`.
	private static func withoutTrailingDirective(_ text: Substring) -> Substring {
		guard
			let range = text.range(of: "//"),
			range.lowerBound != text.startIndex,
			isDirective(text[range.lowerBound...])
		else { return text }

		var code: Substring = text[..<range.lowerBound]
		while code.last?.isWhitespace == true { code = code.dropLast() }
		return code
	}
}

/// Widens the line breaks in front of the lines that need a blank line above them.
private final class BlankLineInserter: SyntaxRewriter {
	private let rule: CommentSpacing
	private let lines: SourceLines
	private let blankAbove: Set<Int>

	init(
		rule: CommentSpacing,
		lines: SourceLines,
		blankAbove: Set<Int>
	) {
		self.rule = rule
		self.lines = lines
		self.blankAbove = blankAbove
		super.init(viewMode: .sourceAccurate)
	}

	override func visit(_ token: TokenSyntax) -> TokenSyntax {
		guard
			rule.shouldFormat(token),
			rule.autofixes(at: token)
		else { return token }

		var offset: Int = token.position.utf8Offset
		var pieces: [TriviaPiece] = []
		var changed: Bool = false

		for piece in token.leadingTrivia {
			defer { offset += piece.sourceLength.utf8Length }

			guard case let .newlines(count) = piece, count == 1 else {
				pieces.append(piece)
				continue
			}

			// The line this break starts.
			let next: Int = lines.line(of: AbsolutePosition(utf8Offset: offset)) + 1
			if blankAbove.contains(next) {
				pieces.append(.newlines(2))
				changed = true
			} else {
				pieces.append(piece)
			}
		}

		return changed ? token.with(\.leadingTrivia, Trivia(pieces: pieces)) : token
	}
}
