//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// End the file with a single newline.
///
/// Guide: tab-indentation (`.editorconfig`: `insert_final_newline = true`). The pretty-printer used
/// to do this; with the printer bypassed, this rule does. Blank lines at the end of the file are
/// removed too, as the printer did. An empty file stays empty.
///
/// Format: Ends the file with one line break, of the kind the file already uses.
@_spi(Rules)
public final class FinalNewline: SyntaxFormatRule {
	public override class var ruleName: String { "final-newline" }

	public static let summary: String = "End the file with a single newline."

	public override func visit(_ node: SourceFileSyntax) -> SourceFileSyntax {
		let endOfFile: TokenSyntax = node.endOfFileToken
		let pieces: [TriviaPiece] = endOfFile.leadingTrivia.pieces
		let isEmpty: Bool = node.statements.isEmpty && pieces.isEmpty
		guard !isEmpty else { return node }

		// Spaces, tabs and line breaks at the very end of the file.
		let kept: [TriviaPiece] = Array(pieces.reversed().drop { $0.isLineBreak || $0.isSpaceOrTab }.reversed())
		let lineBreak: TriviaPiece = LayoutEdits.lineBreak(in: node)
		let wanted: Trivia = Trivia(pieces: kept + [lineBreak])
		guard wanted != endOfFile.leadingTrivia else { return node }

		guard shouldFormat(endOfFile, triviaRange: endOfFile.position..<endOfFile.endPosition) else { return node }

		let keptLength: Int = kept.reduce(0) { $0 + $1.sourceLength.utf8Length }
		let lines: SourceLines = .init(node)
		diagnose("\(Self.summary)", at: AbsolutePosition(utf8Offset: endOfFile.position.utf8Offset + keptLength), in: node, lines: lines)

		guard isRewriting else { return node }

		var result: SourceFileSyntax = node
		result.endOfFileToken = endOfFile.with(\.leadingTrivia, wanted)
		return result
	}
}
