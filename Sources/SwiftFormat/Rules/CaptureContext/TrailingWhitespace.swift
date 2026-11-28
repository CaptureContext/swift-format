//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// Remove spaces and tabs at the end of a line.
///
/// Guide: tab-indentation (`.editorconfig`: `trim_trailing_whitespace = true`). The pretty-printer
/// used to report and remove this; with the printer bypassed, this rule does.
///
/// Whitespace inside multiline string literals is part of the string and inside block comments is
/// part of the comment; both are left alone. A line comment's trailing whitespace is trimmed.
///
/// Format: Removes the whitespace.
@_spi(Rules)
public final class TrailingWhitespace: SyntaxFormatRule {
	public override class var ruleName: String { "trailing-whitespace" }

	public static let summary: String = "Remove trailing whitespace."

	public override func visit(_ node: SourceFileSyntax) -> SourceFileSyntax {
		let lines: SourceLines = .init(node)
		let edits: LayoutEdits = .init(for: node)

		for token in node.tokens(viewMode: .sourceAccurate) {
			// Leading trivia: a line ends before each newline, and at the end of the file.
			let leading: [TriviaPiece] = token.leadingTrivia.pieces
			let leadingEndsLine: Bool = token.tokenKind == .endOfFile
			if let trimmed = trim(leading, endsLine: leadingEndsLine, from: token.position, in: node, lines: lines) {
				edits.setLeadingTrivia(trimmed, of: token)
			}

			// Trailing trivia ends a line when the next token starts one.
			let next: TokenSyntax? = token.nextToken(viewMode: .sourceAccurate)
			let trailingEndsLine: Bool = next.map { $0.leadingTrivia.first?.isLineBreak == true || ($0.tokenKind == .endOfFile && $0.leadingTrivia.isEmpty) } ?? true
			let trailing: [TriviaPiece] = token.trailingTrivia.pieces
			if let trimmed = trim(trailing, endsLine: trailingEndsLine, from: token.endPositionBeforeTrailingTrivia, in: node, lines: lines) {
				edits.setTrailingTrivia(trimmed, of: token)
			}
		}

		return isRewriting ? edits.apply(to: node) : node
	}

	/// The pieces without whitespace before line ends, or nil when there is none to remove.
	///
	/// - Parameters:
	///   - pieces: The trivia.
	///   - endsLine: Whether the end of the trivia is the end of a line.
	///   - start: Where the trivia starts.
	private func trim(
		_ pieces: [TriviaPiece],
		endsLine: Bool,
		from start: AbsolutePosition,
		in tree: SourceFileSyntax,
		lines: SourceLines
	) -> Trivia? {
		var result: [TriviaPiece] = []
		var offset: Int = start.utf8Offset
		var changed: Bool = false

		for (index, piece) in pieces.enumerated() {
			let length: Int = piece.sourceLength.utf8Length
			defer { offset += length }

			let isLineEnd: Bool = index + 1 < pieces.count ? pieces[index + 1].isLineBreak : endsLine
			guard isLineEnd else {
				result.append(piece)
				continue
			}

			switch piece {
			case .spaces, .tabs:
				guard shouldFormat(tree, at: offset, length: length) else {
					result.append(piece)
					continue
				}

				diagnose("\(Self.summary)", at: AbsolutePosition(utf8Offset: offset), in: tree, lines: lines)
				changed = true

			case let .lineComment(text), let .docLineComment(text):
				let trimmedText: Substring = text[..<(text.lastIndex { $0 != " " && $0 != "\t" }.map(text.index(after:)) ?? text.startIndex)]
				guard trimmedText.count < text.count, shouldFormat(tree, at: offset, length: length) else {
					result.append(piece)
					continue
				}

				diagnose("\(Self.summary)", at: AbsolutePosition(utf8Offset: offset + trimmedText.utf8.count), in: tree, lines: lines)
				result.append(piece.isDocComment ? .docLineComment(String(trimmedText)) : .lineComment(String(trimmedText)))
				changed = true

			default:
				result.append(piece)
			}
		}

		// Whitespace removed before a comment that ended the line can leave more whitespace at the
		// end; one pass handles the usual shapes, and the second format run sees nothing to do.
		return changed ? Trivia(pieces: result) : nil
	}

	private func shouldFormat(
		_ tree: SourceFileSyntax,
		at offset: Int,
		length: Int
	) -> Bool {
		let range: Range<AbsolutePosition> = AbsolutePosition(utf8Offset: offset)..<AbsolutePosition(utf8Offset: offset + length)
		guard let token = tree.token(at: AbsolutePosition(utf8Offset: offset)) else { return true }
		return shouldFormat(token, triviaRange: range)
	}
}

extension TriviaPiece {
	fileprivate var isDocComment: Bool {
		if case .docLineComment = self { return true }
		return false
	}
}
