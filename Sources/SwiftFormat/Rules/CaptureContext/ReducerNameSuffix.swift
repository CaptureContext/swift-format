//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format. Ported from the arx-browser StyleChecker.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// Don't append `Reducer` to a `@Reducer` type's name.
///
/// Source: swift-composable-architecture (basic feature). Project-specific, so opt-in.
///
/// ```swift
/// @Reducer struct CounterReducer // ❌
/// ```
///
/// Lint: Reports the type's name.
@_spi(Rules)
public final class ReducerNameSuffix: SyntaxLintRule {
	public override class var ruleName: String { "reducer-name-suffix" }

	public override class var isOptIn: Bool { true }

	internal static let summary: String = "Don't append `Reducer` to a `@Reducer` type's name."

	public override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
		check(node.name, attributes: node.attributes)
		return .visitChildren
	}

	public override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind {
		check(node.name, attributes: node.attributes)
		return .visitChildren
	}

	private func check(
		_ name: TokenSyntax,
		attributes: AttributeListSyntax
	) {
		guard
			ArchitectureSupport.isReducer(attributes),
			name.text.hasSuffix("Reducer"),
			name.text != "Reducer"
		else { return }

		diagnose("\(Self.summary)", on: name)
	}
}
