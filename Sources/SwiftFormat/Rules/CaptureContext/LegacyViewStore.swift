//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format. Ported from the arx-browser StyleChecker.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// Don't use `ViewStore` or `WithViewStore`; read the store directly.
///
/// Source: swift-composable-architecture (SwiftUI). Project-specific, so opt-in.
///
/// Lint: Reports each `ViewStore` or `WithViewStore` identifier.
@_spi(Rules)
public final class LegacyViewStore: SyntaxLintRule {
	public override class var ruleName: String { "legacy-view-store" }

	public override class var isOptIn: Bool { true }

	internal static let summary: String = "Don't use `ViewStore` or `WithViewStore`; read the store directly."

	public override func visit(_ token: TokenSyntax) -> SyntaxVisitorContinueKind {
		guard
			token.tokenKind == .identifier("ViewStore") || token.tokenKind == .identifier("WithViewStore")
		else { return .visitChildren }

		diagnose("\(Self.summary)", on: token)
		return .visitChildren
	}
}
