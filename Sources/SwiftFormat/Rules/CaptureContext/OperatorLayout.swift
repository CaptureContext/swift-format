//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// When an operand of an operator chain spans lines, every operator of the chain starts a line.
///
/// Guide: trailing-operator (swift-style calls-and-operators › Operators): "Reading down the left
/// edge shows the whole structure".
///
/// ```swift
/// // ❌
/// let value = condition1 && (
/// 	condition2
/// 	|| condition3
/// ) && condition5
///
/// // ✅
/// let value = condition1
/// && (
/// 	condition2
/// 	|| condition3
/// )
/// && condition5
/// ```
///
/// A chain is the binary operators of one expression; parentheses end it, so a group is one
/// operand with a chain of its own. An operator that ends its line is `trailing-operator`'s.
///
/// Format: Moves each operator in the middle of a line to the start of its own line, at the
/// indentation of the line the chain starts on. An operator next to a comment is reported but not
/// moved. An operator written without spaces, like the range in `min(…)...upper`, is left alone:
/// at the start of a line it would read as a prefix operator.
@_spi(Rules)
public final class OperatorLayout: SyntaxFormatRule {
	public override class var ruleName: String { "operator-layout" }

	public static let summary: String = "When an operand spans lines, start a line with every operator of its chain."

	public override func visit(_ node: SourceFileSyntax) -> SourceFileSyntax {
		let collector: OperatorLayoutCollector = .init(rule: self, tree: node)
		collector.walk(node)
		return isRewriting ? collector.edits.apply(to: node) : node
	}
}

private final class OperatorLayoutCollector: SyntaxVisitor {
	let rule: OperatorLayout
	let edits: LayoutEdits

	init(rule: OperatorLayout, tree: SourceFileSyntax) {
		self.rule = rule
		self.edits = .init(for: tree)
		super.init(viewMode: .sourceAccurate)
	}

	// An operator chain with an operand that spans lines: every operator of the chain starts a
	// line, at the chain's indentation, so `) && condition` doesn't hide an operator mid-line.
	override func visit(_ node: InfixOperatorExprSyntax) -> SyntaxVisitorContinueKind {
		guard
			node.operator.is(BinaryOperatorExprSyntax.self),
			!Self.isBinaryChainLink(node.parent)
		else { return .visitChildren }

		var operands: [ExprSyntax] = []
		var operators: [TokenSyntax] = []
		Self.flatten(ExprSyntax(node), operands: &operands, operators: &operators)

		let hasMultilineOperand: Bool = operands.contains { $0.trimmedDescription.contains(where: \.isNewline) }
		guard hasMultilineOperand, let first = node.firstToken(viewMode: .sourceAccurate) else { return .visitChildren }

		let indentation: String = first.lineIndentation

		for token in operators {
			guard
				rule.shouldFormat(token),
				!token.leadingTrivia.hasNewline,
				let next = token.nextToken(viewMode: .sourceAccurate),
				!next.leadingTrivia.hasNewline, // An operator that ends its line is `check`'s.
				// An unspaced operator (`lower...upper`) at the start of a line reads as a prefix
				// operator, so it stays where it is.
				!(token.trailingTrivia.isEmpty && next.leadingTrivia.isEmpty)
			else { continue }

			rule.diagnose("`\(token.text)` follows a multiline operand on its line; start the line with it instead.", on: token)

			guard
				let previous = token.previousToken(viewMode: .sourceAccurate),
				!edits.trailingTrivia(of: previous).hasAnyComments,
				!token.leadingTrivia.hasAnyComments
			else { continue }

			edits.setTrailingTrivia(edits.trailingTrivia(of: previous).withoutTrailingWhitespace, of: previous)
			edits.setLeadingTrivia(edits.newLine(indentation: indentation), of: token)
		}

		return .visitChildren
	}

	private static func isBinaryChainLink(_ node: Syntax?) -> Bool {
		node?.as(InfixOperatorExprSyntax.self)?.operator.is(BinaryOperatorExprSyntax.self) == true
	}

	/// The operands and operators of a chain of binary operators, left to right. Parentheses end
	/// the chain: a group is one operand.
	private static func flatten(
		_ expression: ExprSyntax,
		operands: inout [ExprSyntax],
		operators: inout [TokenSyntax]
	) {
		guard
			let infix = expression.as(InfixOperatorExprSyntax.self),
			let binary = infix.operator.as(BinaryOperatorExprSyntax.self)
		else {
			operands.append(expression)
			return
		}

		flatten(infix.leftOperand, operands: &operands, operators: &operators)
		operators.append(binary.operator)
		flatten(infix.rightOperand, operands: &operands, operators: &operators)
	}

}
