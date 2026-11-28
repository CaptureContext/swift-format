//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format. Ported from the arx-browser StyleChecker.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// Don't conform a reducer's `Action` to `Equatable`.
///
/// Source: swift-composable-architecture (basic feature). Project-specific, so opt-in.
///
/// Lint: Reports the `Action` enum's name.
@_spi(Rules)
public final class ReducerActionEquatable: SyntaxLintRule {
	public override class var ruleName: String { "reducer-action-equatable" }

	public override class var isOptIn: Bool { true }

	internal static let summary: String = "Don't conform a reducer's `Action` to `Equatable`."

	public override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
		guard
			ArchitectureSupport.isReducer(node.attributes),
			let action = Self.actionEnum(of: node)
		else { return .visitChildren }

		let conformsToEquatable: Bool = action.inheritanceClause?.inheritedTypes.contains {
			$0.type.trimmedDescription == "Equatable"
		} == true

		if conformsToEquatable {
			diagnose("\(Self.summary)", on: action.name)
		}

		return .visitChildren
	}

	internal static func actionEnum(of node: StructDeclSyntax) -> EnumDeclSyntax? {
		node.memberBlock.members
			.lazy
			.compactMap { $0.decl.as(EnumDeclSyntax.self) }
			.first { $0.name.text == "Action" }
	}
}
