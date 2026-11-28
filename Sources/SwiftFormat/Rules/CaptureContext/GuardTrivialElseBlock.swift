//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format. Ported from the arx-browser StyleChecker, then extended
// with the guard measurements in `GuardShape`.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// A block holding one short statement, in a guard too long for one line, goes on the `else` line
/// below the condition.
///
/// Guide: guard-trivial-else-block (swift-style control-flow › Guard), softened: where the guard
/// fits on one line, the block and the one-liner are both the author's choice and neither is
/// reported.
///
/// ```swift
/// // ✅ both, the guard fits the line
/// guard first > 0 else { return 0 }
///
/// guard first > 0 else {
/// 	return 0
/// }
///
/// // ❌ too long for one line
/// guard let first = candidates.first(where: { $0.isEligibleForTheCurrentSelection }) else {
/// 	return nil
/// }
///
/// // ✅
/// guard let first = candidates.first(where: { $0.isEligibleForTheCurrentSelection })
/// else { return nil }
/// ```
///
/// "Short" is measured: the statement is at most the condition's length plus 16 characters. A
/// block with a comment was expanded on purpose and is left alone. Conditions below `guard` don't
/// fit one line either, so their block joins onto the `else` line.
///
/// `else` on its own line under a condition on the `guard` line is `guard-split-else-block`'s.
///
/// Format: Joins the block onto the `else` line, and moves `else` below the condition.
@_spi(Rules)
public final class GuardTrivialElseBlock: SyntaxFormatRule {
	public override class var ruleName: String { "guard-trivial-else-block" }

	/// The finding for a block whose statement is `statement`.
	public static func summary(statement: String) -> String {
		"Put the short exit on the `else` line, below the condition: `else { \(statement) }`. The guard is too long for one line."
	}

	public override func visit(_ node: SourceFileSyntax) -> SourceFileSyntax {
		let collector: GuardTrivialElseBlockCollector = .init(rule: self, tree: node)
		collector.walk(node)
		return isRewriting ? collector.edits.apply(to: node) : node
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
		let shape: GuardShape = .init(node, measure: rule.context.lineMeasure)
		let isSplitElse: Bool = shape.conditionsShareGuardLine && shape.elseStartsLine

		// A guard that would fit on one line may keep its block: one line or a block is the author's
		// choice there.
		guard
			rule.shouldFormat(node),
			shape.bodyIsMultiline,
			shape.fitsElseLine,
			!isSplitElse,
			!(shape.conditionsOnOneLine && !shape.elseStartsLine && shape.fitsOneLine),
			let statement = shape.singleStatement
		else { return .visitChildren }

		rule.diagnose("\(GuardTrivialElseBlock.summary(statement: statement.trimmedDescription))", on: node.elseKeyword)

		edits.joinBody(of: shape)
		if !shape.elseStartsLine, shape.conditionsOnOneLine, !shape.fitsOneLine, !node.elseKeyword.leadingTrivia.hasAnyComments {
			edits.moveElseDown(in: shape)
		}

		return .visitChildren
	}
}
