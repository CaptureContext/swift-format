//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format. Ported from the arx-browser StyleChecker.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// Handle each action with its own `Pullback` instead of one `switch` in `Update`.
///
/// Guide: tca-pullback-handlers (swift-composable-architecture). Project-specific, so opt-in.
///
/// ```swift
/// // ❌
/// Update { state, action in
/// 	switch action {
/// ```
///
/// 1.x `Reduce` is checked too; legacy-reduce-into reports it on its own.
///
/// Lint: Reports the `switch`.
@_spi(Rules)
public final class ReduceSwitch: SyntaxLintRule {
	public override class var ruleName: String { "reduce-switch" }

	public override class var isOptIn: Bool { true }

	public static let summary: String = "Handle each action with its own `Pullback` instead of one `switch` in `Update`."

	public override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
		guard ["Update", "Reduce"].contains(node.calledExpression.as(DeclReferenceExprSyntax.self)?.baseName.text)
		else { return .visitChildren }

		let closure: ClosureExprSyntax? = node.trailingClosure
		?? node.arguments.first?.expression.as(ClosureExprSyntax.self)

		guard
			let closure,
			let actionName = Self.actionParameterName(closure)
		else { return .visitChildren }

		let switches: [SwitchExprSyntax] = closure.statements.flatMap { statement in
			statement.tokens(viewMode: .sourceAccurate)
				.filter { $0.tokenKind == .keyword(.switch) }
				.compactMap { $0.parent?.as(SwitchExprSyntax.self) }
		}

		for switchExpression in switches {
			let subject: String? = switchExpression.subject.as(DeclReferenceExprSyntax.self)?.baseName.text
			guard subject == actionName else { continue }

			diagnose("\(Self.summary)", on: switchExpression.switchKeyword)
		}

		return .visitChildren
	}

	/// The name of an update closure's second parameter, the action, unless it's ignored.
	private static func actionParameterName(_ closure: ClosureExprSyntax) -> String? {
		let names: [String] = switch closure.signature?.parameterClause {
		case let .simpleInput(parameters):
			parameters.map(\.name.text)

		case let .parameterClause(clause):
			clause.parameters.map { ($0.secondName ?? $0.firstName).text }

		case nil:
			[]
		}

		guard names.count == 2, names[1] != "_" else { return nil }
		return names[1]
	}
}
