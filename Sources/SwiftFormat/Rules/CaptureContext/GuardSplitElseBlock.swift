//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format. Ported from the arx-browser StyleChecker, then given a fix
// with the guard measurements in `GuardShape`.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// An `else` on its own line under a condition that starts on the guard line takes a one-line
/// body.
///
/// Guide: guard-split-else-block (swift-style control-flow › Guard, "never use these shapes").
///
/// ```swift
/// // ❌
/// guard let session = sessions[id]
/// else {
/// 	logger.logError("no session for \(id)")
/// 	return
/// }
///
/// // ✅
/// guard let session = sessions[id] else {
/// 	logger.logError("no session for \(id)")
/// 	return
/// }
/// ```
///
/// Format: When the block holds one statement at most 16 characters longer than the condition, it
/// goes on the `else` line (`else { throw … }`, the two-line shape). Otherwise `else {` moves up to
/// the end of the condition (`condition else {` or `) else {`). Several conditions that start on
/// the `guard` line and span lines are `guard-condition-on-keyword-line`'s to fix; this rule only
/// reports them.
@_spi(Rules)
public final class GuardSplitElseBlock: SyntaxFormatRule {
	public override class var ruleName: String { "guard-split-else-block" }

	public static let summary: String = "An `else` on its own line under a condition that starts on the guard line takes a one-line body; write `guard condition else {` or move the conditions below `guard`."

	public override func visit(_ node: SourceFileSyntax) -> SourceFileSyntax {
		let collector: GuardSplitElseBlockCollector = .init(rule: self, tree: node)
		collector.walk(node)
		return isRewriting ? collector.edits.apply(to: node) : node
	}
}

private final class GuardSplitElseBlockCollector: SyntaxVisitor {
	let rule: GuardSplitElseBlock
	let edits: LayoutEdits

	init(rule: GuardSplitElseBlock, tree: SourceFileSyntax) {
		self.rule = rule
		self.edits = .init(for: tree)
		super.init(viewMode: .sourceAccurate)
	}

	override func visit(_ node: GuardStmtSyntax) -> SyntaxVisitorContinueKind {
		let shape: GuardShape = .init(node, measure: rule.context.lineMeasure)

		guard
			rule.shouldFormat(node),
			shape.conditionsShareGuardLine,
			shape.elseStartsLine,
			shape.bodyIsMultiline
		else { return .visitChildren }

		rule.diagnose("\(GuardSplitElseBlock.summary)", on: node.elseKeyword)

		guard shape.conditionsOnOneLine || node.conditions.count == 1 else { return .visitChildren }

		if shape.fitsElseLine {
			edits.joinBody(of: shape)
		} else if !node.elseKeyword.leadingTrivia.hasAnyComments {
			edits.moveElseUp(in: shape)
		}

		return .visitChildren
	}
}
