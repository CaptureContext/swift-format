//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format. Ported from the arx-browser StyleChecker.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// Prefer a ternary to a one-line `if` expression for a simple assignment.
///
/// Guide: if-expression-assignment (swift-style control-flow › Ternary operators).
///
/// ```swift
/// let output: String = if forceUppercase { string.uppercased() } else { string } // ❌
/// let output = forceUppercase ? string.uppercased() : string // ✅
/// ```
///
/// `if let` and `if case` bind values a ternary can't, so only plain conditions count.
///
/// Lint: Reports the `if`.
@_spi(Rules)
public final class IfExpressionAssignment: SyntaxLintRule {
	public override class var ruleName: String { "if-expression-assignment" }

	internal static let summary: String = "Prefer a ternary to a one-line `if` expression for a simple assignment."

	private var lines: SourceLines?

	public override func visit(_ node: IfExprSyntax) -> SyntaxVisitorContinueKind {
		let isChainHead: Bool = node.parent?.as(IfExprSyntax.self)?.elseBody?.id != node.id
		guard isChainHead else { return .visitChildren }

		let file: SourceLines = .of(node, cache: &lines)

		guard
			node.parent?.is(InitializerClauseSyntax.self) == true,
			node.conditions.allSatisfy(Self.isPlainCondition),
			let elseBlock = node.elseBody?.as(CodeBlockSyntax.self),
			Self.isSingleExpression(node.body),
			Self.isSingleExpression(elseBlock),
			file.startLine(of: node) == file.endLine(of: node)
		else { return .visitChildren }

		diagnose("\(Self.summary)", on: node.ifKeyword)
		return .visitChildren
	}

	private static func isPlainCondition(_ element: ConditionElementSyntax) -> Bool {
		guard case .expression = element.condition else { return false }
		return true
	}

	private static func isSingleExpression(_ block: CodeBlockSyntax) -> Bool {
		block.statements.count == 1 && block.statements.first?.item.is(ExprSyntax.self) == true
	}
}
