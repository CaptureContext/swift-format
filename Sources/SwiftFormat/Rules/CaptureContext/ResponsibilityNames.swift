//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// Name a type after the one job it does.
///
/// Guide: responsibility-names (swift-style fundamentals › Naming).
///
/// ```swift
/// // ⚠️
/// internal final class PaymentManager {}
/// internal enum StringHelper {}
///
/// // ✅
/// internal final class PaymentProcessor {}
/// extension Checkout { internal final class Coordinator {} }
/// internal struct Handler<each Value> {}
/// ```
///
/// Reported: a type named `…Manager`, `…Helper`, `…Handler` or `…Coordinator` with a domain in
/// front. The bare role (`Coordinator` inside `extension Checkout`, a generic `Handler`) is the
/// form the guide accepts, where the surrounding name says what is managed.
///
/// Lint: Reports the declaration; a rename is the author's.
@_spi(Rules)
public final class ResponsibilityNames: SyntaxLintRule {
	public override class var ruleName: String { "responsibility-names" }

	private static let roles: [String] = ["Manager", "Helper", "Handler", "Coordinator"]

	public override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind { check(node.name) }
	public override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind { check(node.name) }
	public override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind { check(node.name) }
	public override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind { check(node.name) }

	private func check(_ name: TokenSyntax) -> SyntaxVisitorContinueKind {
		let text: String = name.text
		if let role = Self.roles.first(where: { text.hasSuffix($0) && text.count > $0.count }) {
			diagnose("Name `\(text)` after the job it does: `\(role)` doesn't say it.", on: name)
		}
		return .visitChildren
	}
}
