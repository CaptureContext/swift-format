//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// Several statements, a comment, or a statement much longer than the condition get an indented
/// `else` block.
///
/// Guide: guard-complex-else-block, and guard-two-line's "a short condition under a much longer
/// exit" (swift-style control-flow › Guard).
///
/// ```swift
/// // ❌
/// guard let self
/// else { throw LocalError.somethingUnexpectedHappened }
///
/// guard let self else { return nil } // The view closed while loading.
///
/// // ✅
/// guard let self else {
/// 	throw LocalError.somethingUnexpectedHappened
/// }
///
/// guard let self else {
/// 	// The view closed while loading.
/// 	return nil
/// }
/// ```
///
/// "Much longer" is measured: more than the condition's length plus 16 characters. The measure
/// only chooses between the two-line and the block shape: a guard written on one line stays on it
/// while it fits the preferred line limit (`guard let value else { throw ProcessError.nilValue }`).
///
/// Format: Puts each statement on its own line one level in, without semicolons, and moves a
/// comment after the closing brace into the block. When `else` is on its own line under a condition
/// on the `guard` line, `else {` moves up to the condition. A comment inside the braces is
/// reported but not moved.
@_spi(Rules)
public final class GuardComplexElseBlock: SyntaxFormatRule {
	public override class var ruleName: String { "guard-complex-else-block" }

	public static let summary: String = "Give several statements, a comment, or a statement more than 16 characters longer than the condition an indented `else` block."

	public override func visit(_ node: SourceFileSyntax) -> SourceFileSyntax {
		let collector: GuardComplexElseBlockCollector = .init(rule: self, tree: node)
		collector.walk(node)
		return isRewriting ? collector.edits.apply(to: node) : node
	}
}

private final class GuardComplexElseBlockCollector: SyntaxVisitor {
	let rule: GuardComplexElseBlock
	let edits: LayoutEdits

	init(rule: GuardComplexElseBlock, tree: SourceFileSyntax) {
		self.rule = rule
		self.edits = .init(for: tree)
		super.init(viewMode: .sourceAccurate)
	}

	override func visit(_ node: GuardStmtSyntax) -> SyntaxVisitorContinueKind {
		let shape: GuardShape = .init(node, measure: rule.context.lineMeasure)
		// The +16 measure only chooses between the two-line and the block shape: a guard written on
		// one line that fits stays on it.
		let isOneLineThatFits: Bool = !shape.elseStartsLine && shape.fitsOneLine
		let statementTooLong: Bool = !isOneLineThatFits
		&& shape.statementLength.map { $0 > shape.conditionLength + GuardShape.elseAllowance } ?? false
		let needsBlock: Bool = node.body.statements.count > 1
		|| shape.bodyHasComment
		|| shape.trailingComment
		|| statementTooLong

		guard
			rule.shouldFormat(node),
			!shape.bodyIsMultiline,
			!node.body.statements.isEmpty,
			needsBlock
		else { return .visitChildren }

		rule.diagnose("\(GuardComplexElseBlock.summary)", on: node.elseKeyword)

		guard !shape.bodyHasComment else { return .visitChildren }

		edits.expandBody(of: shape, unit: rule.context.indentationUnit)

		let conditionEndsOnItsLine: Bool = shape.conditionsOnOneLine || (shape.conditionsShareGuardLine && node.conditions.count == 1)
		if shape.elseStartsLine, conditionEndsOnItsLine, !node.elseKeyword.leadingTrivia.hasAnyComments {
			edits.moveElseUp(in: shape)
		}

		return .visitChildren
	}
}
