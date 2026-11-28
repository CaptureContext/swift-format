//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// A call whose only argument is a broken call opens both on one line.
///
/// Guide: nested-call-hugging (swift-style calls-and-operators › Function calls).
///
/// ```swift
/// // ⚠️
/// someFunctionCall(
/// 	anotherCall(
/// 		arg1: "first-argument",
/// 		arg2: "second-argument"
/// 	)
/// )
///
/// // ✅
/// someFunctionCall(anotherCall(
/// 	arg1: "first-argument",
/// 	arg2: "second-argument"
/// ))
/// ```
///
/// Only when the inner call is the outer call's single argument, a trailing closure aside.
///
/// Lint: Reports the outer call. The wrapped shape is allowed, only not preferred, so it isn't
/// rewritten; `argument-layout` hugs the calls it breaks itself.
@_spi(Rules)
public final class NestedCallHugging: SyntaxLintRule {
	public override class var ruleName: String { "nested-call-hugging" }

	public static let summary: String = "Open a lone nested call on the outer call's line: `outer(inner(`, closing with `))`."

	public override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
		guard
			let list = ListShape(call: node),
			list.counted.count == 1,
			list.elements.count == 1,
			list.isExpanded,
			let lone = list.counted.first?.as(LabeledExprSyntax.self)?.expression.as(FunctionCallExprSyntax.self),
			let inner = ListShape(call: lone),
			!inner.isInline
		else { return .visitChildren }

		diagnose("\(Self.summary)", on: list.leftParen)
		return .visitChildren
	}
}
