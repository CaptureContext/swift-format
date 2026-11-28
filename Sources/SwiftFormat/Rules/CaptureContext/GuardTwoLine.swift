//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// A guard too long for one line puts `else { … }` on the next one.
///
/// Guide: guard-two-line (swift-style control-flow › Guard, medium guards).
///
/// ```swift
/// // ❌
/// guard let first = candidates.first(where: condition) else { throw LocalError.noMatchingCandidatesFound }
///
/// // ✅
/// guard let first = candidates.first(where: condition)
/// else { throw LocalError.noMatchingCandidatesFound }
/// ```
///
/// "Too long" is measured: more than 80 characters from `guard` to the closing brace, not counting
/// indentation, so a guard has the same shape at any depth. A shorter two-line guard stays as
/// written; the guide allows both.
///
/// Format: Moves `else` to the next line, at the guard's indentation.
@_spi(Rules)
public final class GuardTwoLine: SyntaxFormatRule {
	public override class var ruleName: String { "guard-two-line" }

	public static let summary: String = "A guard longer than 80 characters on one line puts `else { … }` on the next line."

	public override func visit(_ node: SourceFileSyntax) -> SourceFileSyntax {
		let collector: GuardTwoLineCollector = .init(rule: self, tree: node)
		collector.walk(node)
		return isRewriting ? collector.edits.apply(to: node) : node
	}
}

private final class GuardTwoLineCollector: SyntaxVisitor {
	let rule: GuardTwoLine
	let edits: LayoutEdits

	init(rule: GuardTwoLine, tree: SourceFileSyntax) {
		self.rule = rule
		self.edits = .init(for: tree)
		super.init(viewMode: .sourceAccurate)
	}

	override func visit(_ node: GuardStmtSyntax) -> SyntaxVisitorContinueKind {
		let shape: GuardShape = .init(node, measure: rule.context.lineMeasure)

		guard
			rule.shouldFormat(node),
			shape.conditionsOnOneLine,
			!shape.elseStartsLine,
			!shape.bodyIsMultiline,
			shape.fitsElseLine,
			!shape.fitsOneLine
		else { return .visitChildren }

		rule.diagnose("\(GuardTwoLine.summary)", on: node.elseKeyword)

		if !node.elseKeyword.leadingTrivia.hasAnyComments {
			edits.moveElseDown(in: shape)
		}

		return .visitChildren
	}
}
