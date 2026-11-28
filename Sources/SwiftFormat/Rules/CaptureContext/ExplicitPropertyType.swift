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
/// A local variable may leave its type out, unless its value is a literal: an integer, float,
/// string, boolean, array or dictionary literal doesn't say which type it becomes.
///
/// ```swift
/// let frame = view.frame // ✅
/// let candidates = isPrimeRequired ? primeCandidates : allCandidates // ✅
/// let statuses = try await Product.SubscriptionInfo.status(for: groupID) // ✅
/// let retryCount = 3 // ❌
/// let retryCount: Int = 3 // ✅
/// ```
///
/// Lint: Reports the property's name. The type is the compiler's to infer, not the formatter's.
@_spi(Rules)
public final class ExplicitPropertyType: SyntaxLintRule {
	public override class var ruleName: String { "explicit-property-type" }

	public static let summary: String = "Give a property an explicit type, unless a property wrapper or macro decides it or the right side names the type of a configuring call."

	public static let localSummary: String = "Give a local set from a literal its type: the literal doesn't say which type it becomes."

	public override func visit(_ node: VariableDeclSyntax) -> SyntaxVisitorContinueKind {
		if Self.isLocal(node) {
			checkLocal(node)
			return .visitChildren
		}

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

	private func checkLocal(_ node: VariableDeclSyntax) {
		for binding in node.bindings {
			guard
				binding.typeAnnotation == nil,
				binding.pattern.is(IdentifierPatternSyntax.self),
				let value = binding.initializer?.value,
				Self.isLiteral(value)
			else { continue }

			diagnose("\(Self.localSummary)", on: binding.pattern)
		}
	}

	/// A declaration in a function, closure, accessor or `switch` case body, not at file scope.
	private static func isLocal(_ node: VariableDeclSyntax) -> Bool {
		guard
			let item = node.parent?.as(CodeBlockItemSyntax.self),
			let list = item.parent?.as(CodeBlockItemListSyntax.self)
		else { return false }

		return !(list.parent?.is(SourceFileSyntax.self) ?? true)
	}

	/// An integer, float, string, boolean, regex, array or dictionary literal, or a negated number.
	private static func isLiteral(_ value: ExprSyntax) -> Bool {
		if let prefix = value.as(PrefixOperatorExprSyntax.self) {
			return prefix.expression.is(IntegerLiteralExprSyntax.self) || prefix.expression.is(FloatLiteralExprSyntax.self)
		}

		return value.is(IntegerLiteralExprSyntax.self)
			|| value.is(FloatLiteralExprSyntax.self)
			|| value.is(StringLiteralExprSyntax.self)
			|| value.is(BooleanLiteralExprSyntax.self)
			|| value.is(RegexLiteralExprSyntax.self)
			|| value.is(ArrayExprSyntax.self)
			|| value.is(DictionaryExprSyntax.self)
	}
}
