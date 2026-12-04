//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format. Ported from the arx-browser StyleChecker.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// Don't conform a feature's `Action` to `Equatable`; tests match received actions by case key path.
///
/// Guide: tca-actions-not-equatable (swift-composable-architecture). Project-specific, so opt-in.
///
/// An `Action` enum outside a `@Feature` is exempt.
///
/// Lint: Reports the `Action` enum's name.
@_spi(Rules)
public final class ReducerActionEquatable: SyntaxLintRule {
	public override class var ruleName: String { "reducer-action-equatable" }

	public override class var isOptIn: Bool { true }

	public static let summary: String = "Don't conform a feature's `Action` to `Equatable`; match received actions by case key path."

	public override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
		guard
			ArchitectureSupport.isFeature(node.attributes),
			let action = ArchitectureSupport.actionEnum(of: node)
		else { return .visitChildren }

		let conformsToEquatable: Bool = action.inheritanceClause?.inheritedTypes.contains {
			$0.type.trimmedDescription == "Equatable"
		} == true

		if conformsToEquatable {
			diagnose("\(Self.summary)", on: action.name)
		}

		return .visitChildren
	}

}
