//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// When a closure only forwards its parameters to an initializer or a static function, pass that
/// function instead: `.map(Item.init)`, `child: ToolbarFeature.init`.
///
/// Guide: function-references (swift-style calls-and-operators › Calls).
///
/// ```swift
/// let items: [Item] = records.map { record in Item(record) } // ❌
/// let items: [Item] = records.map(Item.init) // ✅
/// ```
///
/// Reported for a closure, passed as an argument or trailing, whose body is one call to a type
/// (`Item(…)`, `Item.init(…)`, `Item.make(…)`) taking exactly the closure's parameters, in order,
/// with nothing else in the body: no capture list, `try`, `await`, chained member or trailing
/// closure. A call on an instance (`viewModel.update($0)`, or an unqualified `update($0)`, which
/// may be a method on `self`) is left out: a reference to it captures the instance.
///
/// Lint: Reports the closure. Replacing it can change which overload is picked (`.init` with
/// several matching initializers) and drops the argument's label for a trailing closure, so the
/// reference is the author's to write.
@_spi(Rules)
public final class FunctionReferences: SyntaxLintRule {
	public override class var ruleName: String { "function-references" }

	public static func summary(reference: String) -> String {
		"Pass the function instead of a closure that only calls it: `\(reference)`."
	}

	public override func visit(_ node: ClosureExprSyntax) -> SyntaxVisitorContinueKind {
		guard
			Self.isArgument(node),
			node.signature?.capture == nil,
			node.signature?.effectSpecifiers == nil,
			node.statements.count == 1,
			let call = node.statements.first?.item.as(FunctionCallExprSyntax.self),
			call.trailingClosure == nil,
			call.additionalTrailingClosures.isEmpty,
			let reference = Self.typeReference(call.calledExpression)
		else { return .visitChildren }

		let parameters: [String]? = Self.parameterNames(of: node)
		let arguments: [LabeledExprSyntax] = Array(call.arguments)
		guard let parameters, parameters.count == arguments.count else { return .visitChildren }

		for (parameter, argument) in zip(parameters, arguments) {
			guard argument.expression.as(DeclReferenceExprSyntax.self)?.baseName.text == parameter else { return .visitChildren }
		}

		let labels: String = arguments.contains(where: { $0.label != nil })
			? "(" + arguments.map { ($0.label?.text ?? "_") + ":" }.joined() + ")"
			: ""
		diagnose("\(Self.summary(reference: reference + labels))", on: node.leftBrace)
		return .visitChildren
	}

	/// A closure passed to a call: in its argument list or after it.
	private static func isArgument(_ node: ClosureExprSyntax) -> Bool {
		if node.parent?.is(LabeledExprSyntax.self) == true { return true }
		if let call = node.parent?.as(FunctionCallExprSyntax.self), call.trailingClosure?.id == node.id { return true }
		return node.parent?.is(MultipleTrailingClosureElementSyntax.self) == true
	}

	/// The closure's parameter names, `$0`, `$1`, … for one without a signature; nil when a
	/// parameter is `_` or the shorthand names aren't used in order.
	private static func parameterNames(of node: ClosureExprSyntax) -> [String]? {
		guard let parameterClause = node.signature?.parameterClause else {
			let used: Set<String> = Set(node.statements.tokens(viewMode: .sourceAccurate).compactMap { token in
				if case let .dollarIdentifier(name) = token.tokenKind { return name }
				return nil
			})
			return (0..<used.count).map { "$\($0)" }.allSatisfy(used.contains) ? (0..<used.count).map { "$\($0)" } : nil
		}

		switch parameterClause {
		case let .simpleInput(names):
			let result: [String] = names.map(\.name.text)
			return result.contains("_") ? nil : result
		case let .parameterClause(clause):
			let result: [String] = clause.parameters.map { ($0.secondName ?? $0.firstName).text }
			return result.contains("_") ? nil : result
		}
	}

	/// `Item.init` for a callee that names a type (`Item`, `Item.init`, `Module.Item`), or
	/// `Item.make` for a static member of one; nil for anything else.
	private static func typeReference(_ callee: ExprSyntax) -> String? {
		if let reference = callee.as(DeclReferenceExprSyntax.self) {
			return reference.baseName.text.first?.isUppercase == true ? "\(reference.baseName.text).init" : nil
		}

		guard let member = callee.as(MemberAccessExprSyntax.self), let base = member.base, isTypeName(base) else { return nil }

		let name: String = member.declName.baseName.text
		if name.first?.isUppercase == true { return "\(base.trimmedDescription).\(name).init" }
		return "\(base.trimmedDescription).\(name)"
	}

	/// `Item`, `Module.Item`: every component capitalized.
	private static func isTypeName(_ expression: ExprSyntax) -> Bool {
		if let reference = expression.as(DeclReferenceExprSyntax.self) {
			return reference.baseName.text.first?.isUppercase == true
		}
		if let member = expression.as(MemberAccessExprSyntax.self), let base = member.base {
			return member.declName.baseName.text.first?.isUppercase == true && isTypeName(base)
		}
		return false
	}
}
