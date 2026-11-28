//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format. Ported from the arx-browser StyleChecker.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// Lead continuation lines with their operators instead of ending a line with one.
///
/// Guide: trailing-operator (swift-style calls-and-operators › Operators).
///
/// ```swift
/// // ❌
/// let total: Int = subtotal +
/// shipping +
/// tax
///
/// // ✅
/// let total: Int = subtotal
/// + shipping
/// + tax
/// ```
///
/// Binary operators and a ternary's `?` and `:` count; `=` and `->` don't, so
/// `let value: Type =` may still end a line before a long initializer.
///
/// Format: Moves the operator to the start of the next line, at that line's indentation. A
/// ternary's `?` and `:` go to the indentation of the line the ternary starts on, as
/// `ternary-indentation` asks. An operator next to a comment is reported but not moved.
@_spi(Rules)
public final class TrailingOperator: SyntaxFormatRule {
	public override class var ruleName: String { "trailing-operator" }

	public static let summary: String = "Lead continuation lines with their operators instead of ending a line with one."

	public override func visit(_ node: SourceFileSyntax) -> SourceFileSyntax {
		let collector: TrailingOperatorCollector = .init(rule: self, tree: node)
		collector.walk(node)
		return isRewriting ? collector.edits.apply(to: node) : node
	}
}

private final class TrailingOperatorCollector: SyntaxVisitor {
	let rule: TrailingOperator
	let edits: LayoutEdits

	init(rule: TrailingOperator, tree: SourceFileSyntax) {
		self.rule = rule
		self.edits = .init(for: tree)
		super.init(viewMode: .sourceAccurate)
	}

	override func visit(_ node: BinaryOperatorExprSyntax) -> SyntaxVisitorContinueKind {
		check(node.operator, indentation: nil)
		return .visitChildren
	}

	override func visit(_ node: TernaryExprSyntax) -> SyntaxVisitorContinueKind {
		let ternaryIndentation: String? = node.firstToken(viewMode: .sourceAccurate)?.lineIndentation
		check(node.questionMark, indentation: ternaryIndentation)
		check(node.colon, indentation: ternaryIndentation)
		return .visitChildren
	}

	/// - Parameters:
	///   - token: The operator.
	///   - indentation: Where the operator's new line starts, or nil for the indentation of the
	///     line it joins.
	private func check(
		_ token: TokenSyntax,
		indentation: String?
	) {
		guard
			rule.shouldFormat(token),
			let next = token.nextToken(viewMode: .sourceAccurate),
			next.tokenKind != .endOfFile,
			next.leadingTrivia.hasNewline
		else { return }

		rule.diagnose("`\(token.text)` ends its line; lead the continuation line with it instead.", on: token)

		guard
			let previous = token.previousToken(viewMode: .sourceAccurate),
			!edits.trailingTrivia(of: previous).hasAnyComments,
			!token.leadingTrivia.hasAnyComments,
			!token.trailingTrivia.hasAnyComments,
			!next.leadingTrivia.hasAnyComments
		else { return }

		var lineBreak: Trivia = next.leadingTrivia
		if let indentation { lineBreak = lineBreak.withIndentation(indentation) }

		edits.setTrailingTrivia(edits.trailingTrivia(of: previous).withoutTrailingWhitespace, of: previous)
		edits.setLeadingTrivia(lineBreak, of: token)
		edits.setTrailingTrivia(.space, of: token)
		edits.setLeadingTrivia([], of: next)
	}
}
