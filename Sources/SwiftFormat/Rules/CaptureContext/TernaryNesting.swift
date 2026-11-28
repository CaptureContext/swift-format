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
/// Three levels, parenthesized or not, are reported at the outermost ternary's `?`: use a
/// `switch`. Two parenthesized levels are accepted.
///
/// ```swift
/// let icon: String = isFolder ? (isOpen ? "folder.open" : "folder") : "doc" // ✅
/// let symbol: String = isFolder ? (isShared ? (isOpen ? "a" : "b") : "c") : "doc" // ❌
/// ```
///
/// Lint: Reports the nested ternary's `?` (or the outer one's, for a `then` branch).
@_spi(Rules)
public final class TernaryNesting: SyntaxLintRule {
	public override class var ruleName: String { "ternary-nesting" }

	public static let summary: String = "Parenthesize a ternary nested in another one, or use a `switch` for the mapping."

	public static let depthSummary: String = "Three levels of ternaries don't read well: use a `switch`."

	public override func visit(_ node: TernaryExprSyntax) -> SyntaxVisitorContinueKind {
		if Self.branchOwner(of: node) == nil, Self.depth(of: ExprSyntax(node)) >= 3 {
			diagnose("\(Self.depthSummary)", on: node.questionMark)
		}

		if node.thenExpression.is(TernaryExprSyntax.self) {
			diagnose("\(Self.summary)", on: node.questionMark)
		}

		if let nested = node.elseExpression.as(TernaryExprSyntax.self) {
			diagnose("\(Self.summary)", on: nested.questionMark)
		}

		return .visitChildren
	}

	/// The expression without the parentheses around it.
	private static func unwrapped(_ expression: ExprSyntax) -> ExprSyntax {
		if
			let tuple = expression.as(TupleExprSyntax.self),
			tuple.elements.count == 1,
			let only = tuple.elements.first,
			only.label == nil
		{
			return unwrapped(only.expression)
		}
		return expression
	}

	/// How many ternaries deep an expression goes through its branches; 0 for one that isn't a
	/// ternary.
	private static func depth(of expression: ExprSyntax) -> Int {
		guard let ternary = unwrapped(expression).as(TernaryExprSyntax.self) else { return 0 }
		return 1 + max(depth(of: ternary.thenExpression), depth(of: ternary.elseExpression))
	}

	/// The ternary whose branch this one is, through parentheses.
	private static func branchOwner(of node: TernaryExprSyntax) -> TernaryExprSyntax? {
		var child: Syntax = Syntax(node)
		while let parent = child.parent {
			if let ternary = parent.as(TernaryExprSyntax.self) {
				return ternary.thenExpression.id == child.id || ternary.elseExpression.id == child.id ? ternary : nil
			}
			guard
				parent.is(LabeledExprSyntax.self) || parent.is(LabeledExprListSyntax.self)
					|| (parent.as(TupleExprSyntax.self)?.elements.count == 1)
			else { return nil }
			child = parent
		}
		return nil
	}
}
