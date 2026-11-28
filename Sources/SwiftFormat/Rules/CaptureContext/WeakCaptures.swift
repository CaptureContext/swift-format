//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// A weak `self` is unwrapped once, not chained on every line.
///
/// Guide: weak-captures (swift-style fundamentals › Memory).
///
/// ```swift
/// // ⚠️
/// resource.request().onComplete { [weak self] response in
/// 	self?.updateModel(response)
/// 	self?.render()
/// }
///
/// // ✅
/// resource.request().onComplete { [weak self] response in
/// 	guard let self else { return }
/// 	self.updateModel(response)
/// 	self.render()
/// }
/// ```
///
/// Whether a closure escapes and should capture `self` weakly at all needs type information, and
/// isn't checked.
///
/// Lint: Reports a `[weak self]` closure that uses `self?.` in two or more statements.
@_spi(Rules)
public final class WeakCaptures: SyntaxLintRule {
	public override class var ruleName: String { "weak-captures" }

	public static let summary: String = "Unwrap the weak `self` once: `guard let self else { return }`."

	public override func visit(_ node: ClosureExprSyntax) -> SyntaxVisitorContinueKind {
		let capturesWeakSelf: Bool = node.signature?.capture?.items.contains { item in
			item.specifier?.specifier.tokenKind == .keyword(.weak) && item.name.text == "self" && item.initializer == nil
		} ?? false

		guard capturesWeakSelf else { return .visitChildren }

		let chained: Int = node.statements.count { statement in
			Self.chainsOptionalSelf(Syntax(statement))
		}

		if chained >= 2 { diagnose("\(Self.summary)", on: node.leftBrace) }
		return .visitChildren
	}

	/// Whether `self?` appears in the node, outside nested closures.
	private static func chainsOptionalSelf(_ node: Syntax) -> Bool {
		if node.is(ClosureExprSyntax.self) { return false }
		if
			let chaining = node.as(OptionalChainingExprSyntax.self),
			chaining.expression.as(DeclReferenceExprSyntax.self)?.baseName.tokenKind == .keyword(.self)
		{
			return true
		}
		return node.children(viewMode: .sourceAccurate).contains(where: chainsOptionalSelf)
	}
}
