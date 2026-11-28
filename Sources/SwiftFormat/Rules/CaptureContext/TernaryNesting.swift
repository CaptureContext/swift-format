//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format. Ported from the arx-browser StyleChecker.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// Parenthesize a ternary nested in another one, or use a `switch` for the mapping.
///
/// Guide: ternary-nesting (swift-style control-flow › Ternary operators).
///
/// ```swift
/// // ❌
/// let value = input == .zero
/// ? 0 : input == .one
/// ? 1 : .max
/// ```
///
/// swift-format folds operator sequences before rules run, so an unparenthesized ternary in
/// another one's `else` branch is that ternary's `elseExpression`, and one in its `then` branch
/// is its `thenExpression`. The StyleChecker read the same shapes from unfolded sequences and
/// reports at the same `?`.
///
/// Lint: Reports the nested ternary's `?` (or the outer one's, for a `then` branch).
@_spi(Rules)
public final class TernaryNesting: SyntaxLintRule {
	public override class var ruleName: String { "ternary-nesting" }

	internal static let summary: String = "Parenthesize a ternary nested in another one, or use a `switch` for the mapping."

	public override func visit(_ node: TernaryExprSyntax) -> SyntaxVisitorContinueKind {
		if node.thenExpression.is(TernaryExprSyntax.self) {
			diagnose("\(Self.summary)", on: node.questionMark)
		}

		if let nested = node.elseExpression.as(TernaryExprSyntax.self) {
			diagnose("\(Self.summary)", on: nested.questionMark)
		}

		return .visitChildren
	}
}
