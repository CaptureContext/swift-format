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
/// An `if` chain that chooses a value with three or more conditions is reported too: `if`, two or
/// more `else if` and a final `else`, every branch one expression or `return`, the chain being the
/// value itself (the only statement of a getter, a closure or a function with a result, or the
/// value of an `if` expression). A chain whose branches do things isn't checked: how related its
/// conditions are is the author's call.
///
/// Lint: Reports the switch; `==` may not be pattern matching for every type, so it isn't rewritten.
@_spi(Rules)
public final class SwitchTrue: SyntaxLintRule {
	public override class var ruleName: String { "switch-true" }

	public static let chainSummary: String = "Choose among three or more conditions with `switch true`, one case per condition."

	public override func visit(_ node: IfExprSyntax) -> SyntaxVisitorContinueKind {
		// The chain's first `if` only.
		guard node.parent?.is(IfExprSyntax.self) != true, Self.choosesAValue(node) else { return .visitChildren }

		var conditions: Int = 0
		var current: IfExprSyntax? = node
		var endsWithElse: Bool = false
		while let branch = current {
			conditions += 1
			guard Self.isOneValue(branch.body) else { return .visitChildren }
			switch branch.elseBody {
			case let .ifExpr(next)?: current = next
			case let .codeBlock(block)?:
				guard Self.isOneValue(block) else { return .visitChildren }
				endsWithElse = true
				current = nil
			case nil: current = nil
			}
		}

		if conditions >= 3, endsWithElse {
			diagnose("\(Self.chainSummary)", on: node.ifKeyword)
		}
		return .visitChildren
	}

	/// A block of one expression, or `return` of one.
	private static func isOneValue(_ block: CodeBlockSyntax) -> Bool {
		guard block.statements.count == 1, let item = block.statements.first?.item else { return false }
		if let returnStatement = item.as(ReturnStmtSyntax.self) { return returnStatement.expression != nil }
		guard let expression = item.as(ExprSyntax.self) else { return false }
		return !expression.is(InfixOperatorExprSyntax.self) || expression.as(InfixOperatorExprSyntax.self)?.operator.is(AssignmentExprSyntax.self) == false
	}

	/// The chain is a value: an `if` expression's value, or the only statement of a getter, a
	/// closure or a function with a result.
	private static func choosesAValue(_ node: IfExprSyntax) -> Bool {
		guard let item = node.parent?.as(ExpressionStmtSyntax.self)?.parent?.as(CodeBlockItemSyntax.self) ?? node.parent?.as(CodeBlockItemSyntax.self) else {
			// `let x = if …`, `return if …`.
			return node.parent?.is(InitializerClauseSyntax.self) == true || node.parent?.is(ReturnStmtSyntax.self) == true
		}
		guard let list = item.parent?.as(CodeBlockItemListSyntax.self), list.count == 1 else { return false }

		let owner: Syntax? = list.parent?.is(CodeBlockSyntax.self) == true ? list.parent?.parent : list.parent
		if owner?.is(AccessorBlockSyntax.self) == true || owner?.is(AccessorDeclSyntax.self) == true || owner?.is(ClosureExprSyntax.self) == true {
			return true
		}
		if let function = owner?.as(FunctionDeclSyntax.self) { return function.signature.returnClause != nil }
		return false
	}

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
