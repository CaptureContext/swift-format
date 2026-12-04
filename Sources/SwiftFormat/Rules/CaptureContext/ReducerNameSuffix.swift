//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format. Ported from the arx-browser StyleChecker.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// Name a `@Feature` after what it does, without a `Reducer` suffix.
///
/// Guide: tca-feature-naming (swift-composable-architecture). Project-specific, so opt-in.
///
/// ```swift
/// @Feature struct CounterReducer // ❌
/// @Feature struct Counter // ✅
/// ```
///
/// Lint: Reports the type's name.
@_spi(Rules)
public final class ReducerNameSuffix: SyntaxLintRule {
	public override class var ruleName: String { "reducer-name-suffix" }

	public override class var isOptIn: Bool { true }

	public static let summary: String = "Name a `@Feature` after what it does, without a `Reducer` suffix."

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
			ArchitectureSupport.isFeature(attributes),
			name.text.hasSuffix("Reducer"),
			name.text != "Reducer"
		else { return }

		diagnose("\(Self.summary)", on: name)
	}
}
