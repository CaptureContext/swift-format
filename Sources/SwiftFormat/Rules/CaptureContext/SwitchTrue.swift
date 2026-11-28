//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// `switch true` is for unrelated conditions; when every case tests one value, switch on it.
///
/// Guide: switch-true (swift-style control-flow › Switch).
///
/// ```swift
/// // ⚠️
/// let title: String = switch true {
/// case state == .loading: "Loading"
/// case state == .failed: "Failed"
/// default: "Items"
/// }
///
/// // ✅
/// let title: String = switch state {
/// case .loading: "Loading"
/// case .failed: "Failed"
/// default: "Items"
/// }
/// ```
///
/// Whether an `if` chain should become `switch true` depends on how related its conditions are,
/// and isn't checked.
///
/// Lint: Reports the switch; `==` may not be pattern matching for every type, so it isn't rewritten.
@_spi(Rules)
public final class SwitchTrue: SyntaxLintRule {
	public override class var ruleName: String { "switch-true" }

	public override func visit(_ node: SwitchExprSyntax) -> SyntaxVisitorContinueKind {
		guard node.subject.as(BooleanLiteralExprSyntax.self)?.literal.tokenKind == .keyword(.true) else { return .visitChildren }

		var subjects: [String] = []
		for element in node.cases {
			guard let switchCase = element.as(SwitchCaseSyntax.self) else { return .visitChildren }
			guard case .case(let label) = switchCase.label else { continue }

			for item in label.caseItems {
				guard
					let pattern = item.pattern.as(ExpressionPatternSyntax.self),
					let subject = Self.equalitySubject(pattern.expression)
				else { return .visitChildren }
				subjects.append(subject)
			}
		}

		if subjects.count >= 2, Set(subjects).count == 1, let subject = subjects.first {
			diagnose("Every case tests `\(subject)`: switch on it directly.", on: node.switchKeyword)
		}
		return .visitChildren
	}

	/// `x` in `x == value`, folded or not.
	private static func equalitySubject(_ expression: ExprSyntax) -> String? {
		if let infix = expression.as(InfixOperatorExprSyntax.self), infix.operator.trimmedDescription == "==" {
			return infix.leftOperand.trimmedDescription
		}
		if let sequence = expression.as(SequenceExprSyntax.self), sequence.elements.count == 3 {
			let elements: [ExprSyntax] = Array(sequence.elements)
			guard elements[1].trimmedDescription == "==" else { return nil }
			return elements[0].trimmedDescription
		}
		return nil
	}
}
