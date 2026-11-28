//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format. Ported from the arx-browser StyleChecker.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// Handle actions with `Pullback` handlers instead of switching over them in a `Reduce`.
///
/// Source: arx-browser `.agents/AGENTS.md` (feature actions). Project-specific, so opt-in.
///
/// ```swift
/// // ❌
/// Reduce { state, action in
/// 	switch action {
/// ```
///
/// Lint: Reports the `switch`.
@_spi(Rules)
public final class ReduceSwitch: SyntaxLintRule {
	public override class var ruleName: String { "reduce-switch" }

	public override class var isOptIn: Bool { true }

	internal static let summary: String = "Handle actions with `Pullback` handlers instead of switching over them in a `Reduce`."

	public override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
		guard node.calledExpression.as(DeclReferenceExprSyntax.self)?.baseName.text == "Reduce"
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

	/// The name of a reducer closure's second parameter, the action, unless it's ignored.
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
