//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format. Ported from the arx-browser StyleChecker.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// Align a multiline ternary's `?` and `:` with the line its expression starts on, not with
/// continuation indentation.
///
/// Guide: ternary-indentation (swift-style calls-and-operators › Operators).
///
/// ```swift
/// // ❌
/// let value = condition
/// 	? true
/// 	: false
///
/// // ✅
/// let value = condition
/// ? true
/// : false
/// ```
///
/// Format: Moves a `?` or `:` that starts a line to the indentation of the line the ternary
/// starts on, and moves the branch's continuation lines by the same amount. A branch holding a
/// multiline string literal is reported but not moved: its lines carry their indentation in the
/// literal's text.
@_spi(Rules)
public final class TernaryIndentation: SyntaxFormatRule {
	public override class var ruleName: String { "ternary-indentation" }

	public static let summary: String = "Align a multiline ternary's `?` and `:` with the line its expression starts on, not with continuation indentation."

	public override func visit(_ node: SourceFileSyntax) -> SourceFileSyntax {
		let collector: TernaryIndentationCollector = .init(rule: self, tree: node)
		collector.walk(node)
		return isRewriting ? collector.edits.apply(to: node) : node
	}
}

private final class TernaryIndentationCollector: SyntaxVisitor {
	let rule: TernaryIndentation
	let edits: LayoutEdits

	init(rule: TernaryIndentation, tree: SourceFileSyntax) {
		self.rule = rule
		self.edits = .init(for: tree)
		super.init(viewMode: .sourceAccurate)
	}

	// Pre-order: an outer ternary moves its branches before a nested one aligns with them.
	override func visit(_ node: TernaryExprSyntax) -> SyntaxVisitorContinueKind {
		guard
			rule.shouldFormat(node),
			let first = node.firstToken(viewMode: .sourceAccurate)
		else { return .visitChildren }

		let target: String = first.lineIndentation(counting: edits)
		let branches: [(token: TokenSyntax, branch: ExprSyntax)] = [
			(node.questionMark, node.thenExpression),
			(node.colon, node.elseExpression),
		]

		for (token, branch) in branches where token.leadingTrivia.hasNewline {
			let current: String = edits.leadingTrivia(of: token).indentationAfterLastNewline ?? ""
			guard current != target else { continue }

			rule.diagnose(
				"\(TernaryIndentation.summary) The expression starts at an indentation of \(target.count) characters.",
				on: token
			)

			guard edits.shiftLines(of: Array(branch.tokens(viewMode: .sourceAccurate)), from: current, to: target)
			else { continue }

			edits.setIndentation(target, of: token)
		}

		return .visitChildren
	}
}
