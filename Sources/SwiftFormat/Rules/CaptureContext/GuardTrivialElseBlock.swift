//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format. Ported from the arx-browser StyleChecker, then extended
// with the guard measurements in `GuardShape`.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// A block holding one short statement goes back on the `else` line.
///
/// Guide: guard-trivial-else-block (swift-style control-flow › Guard).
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
/// "Short" is measured: the statement is at most the condition's length plus 16 characters
/// (`return`, `return nil`, `return .none`, `break` and `continue` always are). A block with a
/// comment was expanded on purpose and is left alone. When the joined guard would be longer than 80
/// characters from `guard`, `else { … }` goes on the next line, as `guard-two-line` asks.
///
/// `else` on its own line under a condition on the `guard` line is `guard-split-else-block`'s.
///
/// Format: Joins the block onto the `else` line.
@_spi(Rules)
public final class GuardTrivialElseBlock: SyntaxFormatRule {
	public override class var ruleName: String { "guard-trivial-else-block" }

	public static let summary: String = "A single-statement `else` no longer than the condition plus 16 characters stays on one line: `else { return }`."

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

		guard
			rule.shouldFormat(node),
			shape.bodyIsMultiline,
			shape.fitsElseLine,
			!isSplitElse
		else { return .visitChildren }

		rule.diagnose("\(GuardTrivialElseBlock.summary)", on: node.elseKeyword)

		edits.joinBody(of: shape)
		if !shape.elseStartsLine, shape.conditionsOnOneLine, !shape.fitsOneLine, !node.elseKeyword.leadingTrivia.hasAnyComments {
			edits.moveElseDown(in: shape)
		}

		return .visitChildren
	}
}
