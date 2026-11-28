//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// The measurements the guard layout rules share: guard-trivial-else-block, guard-split-else-block,
// guard-two-line and guard-complex-else-block. Each rule fixes one shape, and each produces the
// shape the others would ask for, so their order doesn't matter.
//
//===----------------------------------------------------------------------===//

import Foundation
import SwiftSyntax

/// How a guard is laid out, and which layout its lengths call for.
///
/// - A guard is one line when `guard … else { … }`, counted from `guard`, fits the preferred line
///   limit (80 characters without indentation by default).
/// - A single-statement `else` stays on one line when the statement is at most the condition's
///   length plus ``elseAllowance``. Longer statements, several statements and comments get a block.
internal struct GuardShape {
	/// The line limit a one-line guard, from `guard` to the closing brace, has to fit: the
	/// configured preferred line limit (80 characters without indentation by default).
	internal let measure: LineMeasure

	/// How much longer than the condition a single `else` statement may be and stay on one line.
	internal static let elseAllowance: Int = 16

	internal let node: GuardStmtSyntax

	/// The first condition is on the `guard` line.
	internal let conditionsShareGuardLine: Bool

	/// Every condition is on the `guard` line.
	internal let conditionsOnOneLine: Bool

	/// The length the `else` statement is weighed against: the conditions as written on the guard
	/// line, or the longest line of a condition when they span lines.
	internal let conditionLength: Int

	/// `else` starts a line.
	internal let elseStartsLine: Bool

	/// The `else` block spans lines.
	internal let bodyIsMultiline: Bool

	/// The block has a comment inside its braces.
	internal let bodyHasComment: Bool

	/// A comment after the closing brace, on its line.
	internal let trailingComment: Bool

	internal init(
		_ node: GuardStmtSyntax,
		measure: LineMeasure
	) {
		self.node = node
		self.measure = measure

		let conditionTokens: [TokenSyntax] = Array(node.conditions.tokens(viewMode: .sourceAccurate))
		self.conditionsShareGuardLine = conditionTokens.first.map { !$0.leadingTrivia.hasNewline } ?? false
		self.conditionsOnOneLine = conditionsShareGuardLine
		&& !conditionTokens.dropFirst().contains { $0.leadingTrivia.hasNewline || $0.trailingTrivia.hasNewline }

		if conditionsOnOneLine {
			self.conditionLength = node.conditions.trimmedDescription.count
		} else {
			self.conditionLength = node.conditions
				.flatMap { $0.condition.trimmedDescription.split(whereSeparator: \.isNewline) }
				.map { $0.trimmingCharacters(in: .whitespaces).count }
				.max() ?? 0
		}

		self.elseStartsLine = node.elseKeyword.leadingTrivia.hasNewline

		let body: CodeBlockSyntax = node.body
		let bodyTokens: [TokenSyntax] = Array(body.tokens(viewMode: .sourceAccurate))
		self.bodyIsMultiline = bodyTokens.dropFirst().contains { $0.leadingTrivia.hasNewline }
		self.bodyHasComment = body.leftBrace.trailingTrivia.hasAnyComments
		|| bodyTokens.dropFirst().contains { $0.leadingTrivia.hasAnyComments }
		|| bodyTokens.dropLast().contains { $0.trailingTrivia.hasAnyComments }
		self.trailingComment = body.rightBrace.trailingTrivia.hasAnyComments
	}

	/// The only statement of the block, when it has one, written on one line.
	internal var singleStatement: CodeBlockItemSyntax? {
		guard
			node.body.statements.count == 1,
			let statement = node.body.statements.first,
			!statement.trimmedDescription.contains(where: \.isNewline)
		else { return nil }

		return statement
	}

	/// The length of the only statement, as `else { … }` would hold it.
	internal var statementLength: Int? {
		singleStatement.map { $0.trimmedDescription.count }
	}

	/// The `else` fits on one line: a single statement, no comments, at most the condition's length
	/// plus the allowance.
	internal var fitsElseLine: Bool {
		guard !bodyHasComment, !trailingComment, let statementLength else { return false }
		return statementLength <= conditionLength + Self.elseAllowance
	}

	/// The whole guard fits on one line: conditions on one line and `guard … else { … }` within the
	/// limit. Only meaningful when ``fitsElseLine``.
	internal var fitsOneLine: Bool {
		guard conditionsOnOneLine, let statementLength else { return false }
		// "guard " + conditions + " else { " + statement + " }"
		return measure.fits(length: 6 + conditionLength + 8 + statementLength + 2, indentation: indentation)
	}

	/// The indentation of the guard's line, which `else` takes when it starts a line.
	internal var indentation: String { node.guardKeyword.lineIndentation }
}

// MARK: - Edits

extension LayoutEdits {
	/// Puts the block's only statement on the `else` line: `else { statement }`.
	internal func joinBody(of shape: GuardShape) {
		guard
			let statement = shape.singleStatement,
			let first = statement.firstToken(viewMode: .sourceAccurate),
			let last = statement.lastToken(viewMode: .sourceAccurate)
		else { return }

		setTrailingTrivia(.space, of: shape.node.body.leftBrace)
		setLeadingTrivia([], of: first)
		setTrailingTrivia(.space, of: last)
		setLeadingTrivia([], of: shape.node.body.rightBrace)
	}

	/// Moves `else` to the start of the next line, at the guard's indentation.
	internal func moveElseDown(in shape: GuardShape) {
		let elseKeyword: TokenSyntax = shape.node.elseKeyword
		guard let previous = elseKeyword.previousToken(viewMode: .sourceAccurate) else { return }

		setTrailingTrivia(trailingTrivia(of: previous).withoutTrailingWhitespace, of: previous)
		setLeadingTrivia(newLine(indentation: shape.indentation), of: elseKeyword)
	}

	/// Moves `else` up to the end of the conditions' last line: `condition else {`.
	internal func moveElseUp(in shape: GuardShape) {
		let elseKeyword: TokenSyntax = shape.node.elseKeyword
		guard let previous = elseKeyword.previousToken(viewMode: .sourceAccurate) else { return }

		setTrailingTrivia(trailingTrivia(of: previous).withoutTrailingWhitespace, of: previous)
		setLeadingTrivia(.space, of: elseKeyword)
	}

	/// Gives each statement of a one-line block its own line one level in, and moves a comment
	/// after the closing brace into the block, above the statements.
	internal func expandBody(
		of shape: GuardShape,
		unit: String
	) {
		let body: CodeBlockSyntax = shape.node.body
		let inner: String = shape.indentation + unit
		let comment: [TriviaPiece] = body.rightBrace.trailingTrivia.pieces.filter(\.isComment)

		setTrailingTrivia(body.leftBrace.trailingTrivia.withoutTrailingWhitespace, of: body.leftBrace)

		for (index, statement) in body.statements.enumerated() {
			guard
				let first = statement.firstToken(viewMode: .sourceAccurate),
				let last = statement.lastToken(viewMode: .sourceAccurate)
			else { continue }

			var leading: [TriviaPiece] = newLine(indentation: inner).pieces
			if index == 0, !comment.isEmpty {
				leading = leading + comment + newLine(indentation: inner).pieces
			}

			setLeadingTrivia(Trivia(pieces: leading), of: first)
			setTrailingTrivia(trailingTrivia(of: last).withoutTrailingWhitespace, of: last)
			if let semicolon = statement.semicolon { removeToken(semicolon) }
		}

		setLeadingTrivia(newLine(indentation: shape.indentation), of: body.rightBrace)
		if !comment.isEmpty { setTrailingTrivia([], of: body.rightBrace) }
	}
}
