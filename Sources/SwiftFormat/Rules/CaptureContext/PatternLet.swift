//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// Write `case let .x(value)`, not `case .x(let value)`.
///
/// Guide: pattern-let (swift-style control-flow › Switch). The opposite of upstream's
/// `UseLetInEveryBoundCaseVariable`, which the fork turns off.
///
/// ```swift
/// case .search(let query, let engine): // ❌
/// case let .search(query, engine): // ✅
/// ```
///
/// Applies to `switch` cases, `if case`, `guard case`, `while case` and `for case`.
///
/// Format: Moves the binding keyword in front of the pattern when every name in the pattern is
/// bound with the same keyword. A pattern that also matches against an existing value by name
/// (`.labeled(label, let value)`) or mixes `let` and `var` keeps its form: hoisting would turn the
/// name into a new binding or doesn't compile, which is where the guide allows the other form.
@_spi(Rules)
public final class PatternLet: SyntaxFormatRule {
	public override class var ruleName: String { "pattern-let" }

	internal static let summary: String = "Write `case let .x(value)`, not `case .x(let value)`."

	public override func visit(_ node: SwitchCaseItemSyntax) -> SwitchCaseItemSyntax {
		guard let hoisted = hoist(node.pattern) else { return super.visit(node) }

		var result: SwitchCaseItemSyntax = node
		result.pattern = hoisted
		return result
	}

	public override func visit(_ node: MatchingPatternConditionSyntax) -> MatchingPatternConditionSyntax {
		guard let hoisted = hoist(node.pattern) else { return super.visit(node) }

		var result: MatchingPatternConditionSyntax = node
		result.pattern = hoisted
		return result
	}

	public override func visit(_ node: ForStmtSyntax) -> StmtSyntax {
		guard
			node.caseKeyword != nil,
			let hoisted = hoist(node.pattern),
			var result = super.visit(node).as(ForStmtSyntax.self)
		else { return super.visit(node) }

		// The body is visited while attached, where positions still match the context.
		result.pattern = hoisted
		return StmtSyntax(result)
	}

	/// The pattern with its bindings hoisted, or nil when it has none to hoist or can't be hoisted.
	private func hoist(_ pattern: PatternSyntax) -> PatternSyntax? {
		guard
			shouldFormat(pattern),
			let expressionPattern = pattern.as(ExpressionPatternSyntax.self),
			let specifier = Self.hoistableSpecifier(in: expressionPattern.expression)
		else { return nil }

		diagnose("\(Self.summary)", on: specifier)

		let stripped: ExprSyntax = BindingRemover(viewMode: .sourceAccurate)
			.rewrite(expressionPattern.expression)
			.cast(ExprSyntax.self)

		let binding: ValueBindingPatternSyntax = .init(
			bindingSpecifier: specifier
				.with(\.leadingTrivia, expressionPattern.leadingTrivia)
				.with(\.trailingTrivia, .space),
			pattern: ExpressionPatternSyntax(expression: stripped.with(\.leadingTrivia, []))
		)

		return PatternSyntax(binding)
	}

	/// The first binding keyword in the expression, when every binding in it uses the same keyword
	/// and no bare name would turn into a new binding once the keyword moves out.
	private static func hoistableSpecifier(in expression: ExprSyntax) -> TokenSyntax? {
		let finder: BindingFinder = .init(viewMode: .sourceAccurate)
		finder.walk(expression)

		guard
			finder.isHoistable,
			let first = finder.specifiers.first,
			finder.specifiers.allSatisfy({ $0.tokenKind == first.tokenKind })
		else { return nil }

		return first
	}
}

/// Collects the binding keywords inside a pattern's expression and checks it can be hoisted.
private final class BindingFinder: SyntaxVisitor {
	var specifiers: [TokenSyntax] = []
	var isHoistable: Bool = true

	override func visit(_ node: PatternExprSyntax) -> SyntaxVisitorContinueKind {
		guard
			let binding = node.pattern.as(ValueBindingPatternSyntax.self),
			binding.pattern.is(IdentifierPatternSyntax.self) || binding.pattern.is(WildcardPatternSyntax.self)
		else {
			isHoistable = false
			return .skipChildren
		}

		specifiers.append(binding.bindingSpecifier)
		return .skipChildren
	}

	// Under a hoisted `let`, a bare name is a new binding instead of a value to match. Names that
	// are part of a member access (`Foo.bar`, `.some`) stay expressions.
	override func visit(_ node: DeclReferenceExprSyntax) -> SyntaxVisitorContinueKind {
		if node.parent?.is(MemberAccessExprSyntax.self) != true { isHoistable = false }
		return .skipChildren
	}

	// A closure or nested scope in a pattern isn't something to rewrite.
	override func visit(_ node: ClosureExprSyntax) -> SyntaxVisitorContinueKind {
		isHoistable = false
		return .skipChildren
	}
}

/// Replaces each `let name` inside a pattern's expression with `name`.
private final class BindingRemover: SyntaxRewriter {
	override func visit(_ node: PatternExprSyntax) -> ExprSyntax {
		guard let binding = node.pattern.as(ValueBindingPatternSyntax.self) else { return ExprSyntax(node) }

		var result: PatternExprSyntax = node
		result.pattern = binding.pattern.with(\.leadingTrivia, binding.leadingTrivia)
		return ExprSyntax(result)
	}
}
