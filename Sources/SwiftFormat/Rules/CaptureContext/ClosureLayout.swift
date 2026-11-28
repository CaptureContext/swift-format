//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// A line past the limit because of a single-line closure breaks inside the closure.
///
/// ```swift
/// // ❌
/// unpinnedTabs: Array(ids[4...]).enumerated().filter { !$0.offset.isMultiple(of: 2) }.map(\.element)
///
/// // ✅
/// unpinnedTabs: Array(ids[4...]).enumerated().filter {
/// 	!$0.offset.isMultiple(of: 2)
/// }.map(\.element)
/// ```
///
/// A closure whose braces are on one line around a body that spans lines (`{ a(); b(⏎…⏎)) }`)
/// breaks the same way, whatever its length.
///
/// The closure breaks after `{`, or after `in` when it has a signature; its statements go one per
/// line, one level in, and `}` closes at the line's indentation. The outermost closure on the line
/// breaks first, the leftmost of siblings, and the lines that leaves are measured again.
///
/// A closure written as `{ $0` with its chain starting on the next line is the author's
/// declarative-configuration shape: it isn't on one line, so it's left as it is.
///
/// Left alone: closures in an argument other than the last of a one-line argument list (breaking
/// one would break the list too, which is `argument-layout`'s to decide), in `if`, `guard` and
/// `while` conditions, in one-line blocks of those statements (`else { return .run { … } }`), in
/// string interpolations, and closures holding a comment or a multiline string literal.
///
/// Format: Breaks the closure as above.
@_spi(Rules)
public final class ClosureLayout: SyntaxFormatRule {
	public override class var ruleName: String { "closure-layout" }

	public static let summary: String = "Break a single-line closure on a line past its limit: after `{`, or after `in`."

	public override func visit(_ node: SourceFileSyntax) -> SourceFileSyntax {
		let collector: ClosureLayoutCollector = .init(rule: self, tree: node)
		collector.walk(node)
		return isRewriting ? collector.edits.apply(to: node) : node
	}
}

private final class ClosureLayoutCollector: SyntaxVisitor {
	let rule: ClosureLayout
	let edits: LayoutEdits

	init(rule: ClosureLayout, tree: SourceFileSyntax) {
		self.rule = rule
		self.edits = .init(for: tree)
		super.init(viewMode: .sourceAccurate)
	}

	// Pre-order: the outermost closure breaks first, and the closures inside it are measured on
	// the lines it leaves.
	override func visit(_ node: ClosureExprSyntax) -> SyntaxVisitorContinueKind {
		guard
			rule.shouldFormat(node),
			!node.statements.isEmpty,
			Self.hasInlineBraces(node),
			!Self.isLeftAlone(node)
		else { return .visitChildren }

		// On one line and past the limit, or with braces on one line around a body that spans lines
		// (`{ a(); b(⏎…⏎)) }`), which only the closure's own break reads well.
		let bodySpansLines: Bool = !Self.isOnOneLine(node)
		let isTooLong: Bool = {
			guard !bodySpansLines, let (text, indentation) = edits.fullLineText(containing: node.leftBrace) else { return false }
			return !rule.context.lineMeasure.fits(localLength: text.count, lineLength: text.count, indentation: indentation, elements: 1)
		}()

		guard bodySpansLines || isTooLong else { return .visitChildren }

		rule.diagnose("\(ClosureLayout.summary)", on: node.leftBrace)

		let opening: TokenSyntax = node.signature?.inKeyword ?? node.leftBrace
		let lineIndentation: String = edits.effectiveLineIndentation(of: node.leftBrace)
		let inner: String = lineIndentation + rule.context.indentationUnit

		edits.setTrailingTrivia(edits.trailingTrivia(of: opening).withoutTrailingWhitespace, of: opening)

		for statement in node.statements {
			guard
				let first = statement.firstToken(viewMode: .sourceAccurate),
				let last = statement.lastToken(viewMode: .sourceAccurate)
			else { continue }

			edits.setLeadingTrivia(edits.newLine(indentation: inner), of: first)
			edits.shiftContinuationLines(of: statement, from: lineIndentation, to: inner)
			edits.setTrailingTrivia(edits.trailingTrivia(of: last).withoutTrailingWhitespace, of: last)
			if let semicolon = statement.semicolon { edits.removeToken(semicolon) }
		}

		edits.setLeadingTrivia(edits.newLine(indentation: lineIndentation), of: node.rightBrace)
		return .visitChildren
	}

	/// The first statement starts on the line of `{` and `}` closes on the last statement's line.
	private static func hasInlineBraces(_ node: ClosureExprSyntax) -> Bool {
		let startsLine: Bool = node.statements.first?.firstToken(viewMode: .sourceAccurate)?.leadingTrivia.hasNewline ?? true
		let opensSignatureLine: Bool = node.signature?.inKeyword.nextToken(viewMode: .sourceAccurate)?.leadingTrivia.hasNewline ?? false
		return !startsLine && !opensSignatureLine && !node.rightBrace.leadingTrivia.hasNewline
	}

	/// Every token of the closure is on the line of `{`.
	private static func isOnOneLine(_ node: ClosureExprSyntax) -> Bool {
		!node.tokens(viewMode: .sourceAccurate).dropFirst().contains { $0.leadingTrivia.hasNewline }
	}

	private static func isLeftAlone(_ node: ClosureExprSyntax) -> Bool {
		let tokens = node.tokens(viewMode: .sourceAccurate)
		let holdsUnmovableContent: Bool = tokens.contains { token in
			token.tokenKind == .multilineStringQuote || token.leadingTrivia.hasAnyComments || token.trailingTrivia.hasAnyComments
		}
		if holdsUnmovableContent { return true }

		var ancestor: Syntax? = node.parent
		var child: Syntax = Syntax(node)

		while let current = ancestor {
			if current.is(ExpressionSegmentSyntax.self) || current.is(ConditionElementSyntax.self) { return true }


			// An argument other than the last of a one-line list.
			if
				let argument = child.as(LabeledExprSyntax.self),
				let list = current.as(LabeledExprListSyntax.self),
				argument.id != list.last?.id,
				!list.contains(where: { $0.leadingTrivia.hasNewline })
			{
				return true
			}

			// Stop at the statement the closure is in; a statement in another closure's body is still
			// inside that closure's line.
			let isClosureStatement: Bool = current.parent?.parent?.is(ClosureExprSyntax.self) == true

			// A one-line block of a guard, `if` or loop (`else { return .run { … } }`) is laid out by
			// the rules for those statements.
			if
				current.is(CodeBlockItemSyntax.self),
				let block = current.parent?.parent?.as(CodeBlockSyntax.self),
				!block.rightBrace.leadingTrivia.hasNewline,
				!(block.statements.first?.leadingTrivia.hasNewline ?? true)
			{
				return true
			}

			if (current.is(CodeBlockItemSyntax.self) && !isClosureStatement) || current.is(MemberBlockItemSyntax.self) { break }

			child = current
			ancestor = current.parent
		}

		return false
	}
}

// MARK: - Whole lines

extension LayoutEdits {
	/// The line `token` is on, as these edits leave it, from its first token through its last,
	/// and the line's indentation.
	internal func fullLineText(containing token: TokenSyntax) -> (String, String)? {
		var end: TokenSyntax = token

		while
			!trailingTrivia(of: end).hasNewline,
			let next = end.nextToken(viewMode: .sourceAccurate),
			next.tokenKind != .endOfFile,
			!leadingTrivia(of: next).hasNewline
		{
			end = next
		}

		guard let line = lineText(of: token, through: end) else { return nil }
		return (line.text, line.indentation)
	}
}
