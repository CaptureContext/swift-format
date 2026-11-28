//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format. Ported from the arx-browser StyleChecker.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// A bare `return`, `return nil`, `return .none`, `break` or `continue` stays on the `else`
/// line: `else { return }`.
///
/// Guide: guard-trivial-else-block (swift-style control-flow › Conditional statements, Guard).
///
/// ```swift
/// // ❌
/// guard let self else {
/// 	return nil
/// }
///
/// // ✅
/// guard let self else { return nil }
/// ```
///
/// A block with a comment in it was expanded on purpose and is left alone.
///
/// Format: Joins the block onto the `else` line. Whether the guard is then too long for one line,
/// and should take two (`guard-two-line`), is a judgement of its weight this rule doesn't make.
@_spi(Rules)
public final class GuardTrivialElseBlock: SyntaxFormatRule {
	public override class var ruleName: String { "guard-trivial-else-block" }

	public static let summary: String = "A bare return, `return nil`, `return .none`, `break` or `continue` stays on the `else` line: `else { return }`."

	public override func visit(_ node: SourceFileSyntax) -> SourceFileSyntax {
		let collector: GuardTrivialElseBlockCollector = .init(rule: self, tree: node)
		collector.walk(node)
		return isRewriting ? collector.edits.apply(to: node) : node
	}

	/// A block whose only content is `return`, `return nil`, `return .none`, `break` or `continue`,
	/// with no comment that would explain why it was expanded.
	internal static func isTrivialExit(_ block: CodeBlockSyntax) -> Bool {
		guard
			block.statements.count == 1,
			let statement = block.statements.first,
			!block.leftBrace.trailingTrivia.contains(where: \.isComment),
			!statement.leadingTrivia.contains(where: \.isComment),
			!statement.trailingTrivia.contains(where: \.isComment),
			!block.rightBrace.leadingTrivia.contains(where: \.isComment)
		else { return false }

		switch Syntax(statement.item).as(SyntaxEnum.self) {
		case let .returnStmt(returnStatement):
			guard let expression = returnStatement.expression else { return true }
			if expression.is(NilLiteralExprSyntax.self) { return true }

			guard let member = expression.as(MemberAccessExprSyntax.self)
			else { return false }

			return member.base == nil && member.declName.baseName.text == "none"

		case let .breakStmt(breakStatement):
			return breakStatement.label == nil

		case let .continueStmt(continueStatement):
			return continueStatement.label == nil

		default:
			return false
		}
	}
}

private final class GuardTrivialElseBlockCollector: SyntaxVisitor {
	let rule: GuardTrivialElseBlock
	let edits: LayoutEdits

	init(rule: GuardTrivialElseBlock, tree: SourceFileSyntax) {
		self.rule = rule
		self.edits = .init(for: tree)
		super.init(viewMode: .sourceAccurate)
	}

	override func visit(_ node: GuardStmtSyntax) -> SyntaxVisitorContinueKind {
		let block: CodeBlockSyntax = node.body
		let isMultiline: Bool = block.statements.first?.leadingTrivia.hasNewline == true
		|| block.rightBrace.leadingTrivia.hasNewline

		guard
			rule.shouldFormat(node),
			isMultiline,
			GuardTrivialElseBlock.isTrivialExit(block),
			let statement = block.statements.first,
			let first = statement.firstToken(viewMode: .sourceAccurate),
			let last = statement.lastToken(viewMode: .sourceAccurate)
		else { return .visitChildren }

		rule.diagnose("\(GuardTrivialElseBlock.summary)", on: node.elseKeyword)

		edits.setTrailingTrivia(.space, of: block.leftBrace)
		edits.setLeadingTrivia([], of: first)
		edits.setTrailingTrivia(.space, of: last)
		edits.setLeadingTrivia([], of: block.rightBrace)

		return .visitChildren
	}
}
