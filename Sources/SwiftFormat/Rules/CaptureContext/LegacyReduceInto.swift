//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format. Ported from the arx-browser StyleChecker.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// Don't implement `reduce(into:action:)`; compose a `body`.
///
/// Source: swift-composable-architecture (basic feature). Project-specific, so opt-in.
///
/// Lint: Reports the function's name.
@_spi(Rules)
public final class LegacyReduceInto: SyntaxLintRule {
	public override class var ruleName: String { "legacy-reduce-into" }

	public override class var isOptIn: Bool { true }

	internal static let summary: String = "Don't implement `reduce(into:action:)`; compose a `body`."

	public override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
		guard node.name.text == "reduce" else { return .visitChildren }

		let labels: [String] = node.signature.parameterClause.parameters.map(\.firstName.text)
		guard labels == ["into", "action"] else { return .visitChildren }

		diagnose("\(Self.summary)", on: node.name)
		return .visitChildren
	}
}
