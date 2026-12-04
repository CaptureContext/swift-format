//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
//===----------------------------------------------------------------------===//

import SwiftParser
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
/// Format: Unwraps `self` once when that changes nothing: every statement of the closure is an
/// expression that starts with `self?.`, `self` appears only that way, and no nested closure uses
/// it. Each statement then does nothing when `self` is gone, as an early `return` does. `autofix`
/// (see `Autofix`) is on by default.
///
/// Lint: Reports a `[weak self]` closure that uses `self?.` in two or more statements.
@_spi(Rules)
public final class WeakCaptures: SyntaxFormatRule {
	public override class var ruleName: String { "weak-captures" }

	public static let summary: String = "Unwrap the weak `self` once: `guard let self else { return }`."

	public override func visit(_ node: ClosureExprSyntax) -> ExprSyntax {
		let capturesWeakSelf: Bool = node.signature?.capture?.items.contains { item in
			item.specifier?.specifier.tokenKind == .keyword(.weak) && item.name.text == "self" && item.initializer == nil
		} ?? false

		guard capturesWeakSelf else { return super.visit(node) }

		let chained: Int = node.statements.count { statement in
			Self.chainsOptionalSelf(Syntax(statement))
		}
		guard chained >= 2 else { return super.visit(node) }

		diagnose("\(Self.summary)", on: node.leftBrace)

		let fixes: Bool = Self.canUnwrap(node) && shouldFormat(node) && autofixes(at: node)
		let visited: ExprSyntax = super.visit(node)
		guard fixes, let closure = visited.as(ClosureExprSyntax.self), let first = closure.statements.first else { return visited }

		let unwrapped: [CodeBlockItemSyntax] = closure.statements.map { SelfUnwrapper().rewrite($0).cast(CodeBlockItemSyntax.self) }
		let indentation: [TriviaPiece] = Array(first.leadingTrivia.reversed().prefix { $0.isSpaceOrTab }.reversed())
		guard let guardStatement = Parser.parse(source: "guard let self else { return }").statements.first else { return visited }

		var statements: [CodeBlockItemSyntax] = unwrapped
		statements[0] = statements[0].with(\.leadingTrivia, Trivia(pieces: [.newlines(1)] + indentation))
		statements.insert(guardStatement.with(\.leadingTrivia, first.leadingTrivia), at: 0)

		return ExprSyntax(closure.with(\.statements, CodeBlockItemListSyntax(statements)))
	}

	/// Whether every statement is an expression that starts with `self?`, `self` appears nowhere
	/// else, and no nested closure mentions it.
	private static func canUnwrap(_ node: ClosureExprSyntax) -> Bool {
		node.statements.allSatisfy { statement in
			guard let expression = statement.item.as(ExprSyntax.self), Self.startsWithOptionalSelf(expression) else { return false }
			return Self.selfUses(in: Syntax(expression)).allSatisfy { $0 }
		}
	}

	/// The root of a chain or an assignment's target: `self?.a.b()`, `self?.value = x`.
	private static func startsWithOptionalSelf(_ expression: ExprSyntax) -> Bool {
		var current: ExprSyntax = expression
		while true {
			if let assignment = current.as(InfixOperatorExprSyntax.self), assignment.operator.is(AssignmentExprSyntax.self) {
				current = assignment.leftOperand
			} else if let call = current.as(FunctionCallExprSyntax.self) {
				current = call.calledExpression
			} else if let member = current.as(MemberAccessExprSyntax.self), let base = member.base {
				current = base
			} else if let chaining = current.as(OptionalChainingExprSyntax.self) {
				return chaining.expression.as(DeclReferenceExprSyntax.self)?.baseName.tokenKind == .keyword(.self)
					|| Self.startsWithOptionalSelf(chaining.expression)
			} else if let subscriptCall = current.as(SubscriptCallExprSyntax.self) {
				current = subscriptCall.calledExpression
			} else {
				return false
			}
		}
	}

	/// For each `self` in the node: whether it is `self?` outside nested closures. A `self` in a
	/// nested closure counts as `false`: there it would stop being optional.
	private static func selfUses(in node: Syntax, nested: Bool = false) -> [Bool] {
		if let reference = node.as(DeclReferenceExprSyntax.self), reference.baseName.tokenKind == .keyword(.self) {
			return [!nested && reference.parent?.is(OptionalChainingExprSyntax.self) == true]
		}
		let isClosure: Bool = node.is(ClosureExprSyntax.self)
		return node.children(viewMode: .sourceAccurate).flatMap { selfUses(in: $0, nested: nested || isClosure) }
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

/// `self?` as `self`, outside nested closures.
private final class SelfUnwrapper: SyntaxRewriter {
	init() {
		super.init(viewMode: .sourceAccurate)
	}

	override func visit(_ node: ClosureExprSyntax) -> ExprSyntax {
		ExprSyntax(node)
	}

	override func visit(_ node: OptionalChainingExprSyntax) -> ExprSyntax {
		guard node.expression.as(DeclReferenceExprSyntax.self)?.baseName.tokenKind == .keyword(.self) else {
			return super.visit(node)
		}
		return node.expression.with(\.trailingTrivia, node.questionMark.trailingTrivia)
	}
}
