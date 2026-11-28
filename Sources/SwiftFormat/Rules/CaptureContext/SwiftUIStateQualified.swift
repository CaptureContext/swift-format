//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format. Ported from the arx-browser StyleChecker.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// Qualify SwiftUI state as `@SwiftUI.State`.
///
/// Guide: swiftui-state-qualified (swift-style declarations › General rules).
///
/// The qualified name always means SwiftUI's wrapper, also in code that imports the Composable
/// Architecture or defines its own `State` types.
///
/// Format: Rewrites `@State` as `@SwiftUI.State`.
@_spi(Rules)
public final class SwiftUIStateQualified: SyntaxFormatRule {
	public override class var ruleName: String { "swiftui-state-qualified" }

	internal static let summary: String = "Qualify SwiftUI state as `@SwiftUI.State`."

	public override func visit(_ node: AttributeSyntax) -> AttributeSyntax {
		guard
			let name = node.attributeName.as(IdentifierTypeSyntax.self),
			name.name.text == "State",
			name.genericArgumentClause == nil
		else { return super.visit(node) }

		guard shouldFormat(node) else { return node }

		diagnose("\(Self.summary)", on: node)

		let qualified: MemberTypeSyntax = .init(
			leadingTrivia: name.leadingTrivia,
			baseType: IdentifierTypeSyntax(name: .identifier("SwiftUI")),
			period: .periodToken(),
			name: name.name.with(\.leadingTrivia, []).with(\.trailingTrivia, []),
			trailingTrivia: name.trailingTrivia
		)

		var result: AttributeSyntax = node
		result.attributeName = TypeSyntax(qualified)
		return result
	}
}
