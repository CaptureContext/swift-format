//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format. Ported from the arx-browser StyleChecker.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// Give a property an explicit type, unless a property wrapper or macro decides it or the right
/// side names the type of a configuring call.
///
/// Guide: explicit-property-type (swift-style declarations › General rules).
///
/// ```swift
/// private var canGoForward = false // ❌
/// private var canGoForward: Bool = false // ✅
///
/// // ✅ Declarative configuration names the type on the right side.
/// let someView = SomeView() { $0
/// 	.backgroundColor(.red)
/// }
/// ```
///
/// Properties only: the guide lets local variables infer their type.
///
/// Lint: Reports the property's name. The type is the compiler's to infer, not the formatter's.
@_spi(Rules)
public final class ExplicitPropertyType: SyntaxLintRule {
	public override class var ruleName: String { "explicit-property-type" }

	internal static let summary: String = "Give a property an explicit type, unless a property wrapper or macro decides it or the right side names the type of a configuring call."

	public override func visit(_ node: VariableDeclSyntax) -> SyntaxVisitorContinueKind {
		guard node.parent?.is(MemberBlockItemSyntax.self) == true else { return .visitChildren }

		for binding in node.bindings {
			guard
				binding.typeAnnotation == nil,
				binding.pattern.is(IdentifierPatternSyntax.self),
				let value = binding.initializer?.value
			else { continue }

			if value.as(FunctionCallExprSyntax.self)?.trailingClosure != nil { continue }

			diagnose("\(Self.summary)", on: binding.pattern)
		}

		return .visitChildren
	}
}
