//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// When the type is explicit on the left, omit it on the right.
///
/// Guide: type-on-the-left (swift-style declarations › Properties).
///
/// ```swift
/// // ❌
/// let cardView: CardView = CardView(model: cardModel, style: cardStyle)
/// let view: SomeView = SomeView()
/// let value: Value = Value.custom(0)
///
/// // ✅
/// let cardView: CardView = .init(model: cardModel, style: cardStyle)
/// let view: SomeView = .init()
/// let value: Value = .custom(0)
/// ```
///
/// Only where the right side names the annotated type exactly: `T(…)`, `T.init(…)`, `T.member`
/// and `T.member(…)` with `T` written as in the annotation. A declaration without a type
/// (`let value = Value.custom(0)`) is `explicit-property-type`'s: the type to write can't always be
/// read from the right side (`URL(string:)` returns an optional).
///
/// Format: Replaces the type on the right with an implicit member: `.init(…)`, `.member`.
@_spi(Rules)
public final class TypeOnTheLeft: SyntaxFormatRule {
	public override class var ruleName: String { "type-on-the-left" }

	public static let summary: String = "The type is on the left: omit it on the right, as `.init(…)` or `.member`."

	public override func visit(_ node: SourceFileSyntax) -> SourceFileSyntax {
		let collector: Collector = .init(rule: self)
		collector.walk(node)
		guard isRewriting, !collector.bases.isEmpty else { return node }
		return Rewriter(bases: collector.bases).visit(node)
	}

	/// What to do with the right side's expression: replace a call's callee with `.init`, or drop
	/// a member access's base.
	fileprivate enum Edit {
		case calleeToInit
		case dropBase
	}

	private final class Collector: SyntaxVisitor {
		let rule: TypeOnTheLeft
		var bases: [SyntaxIdentifier: Edit] = [:]

		init(rule: TypeOnTheLeft) {
			self.rule = rule
			super.init(viewMode: .sourceAccurate)
		}

		override func visit(_ node: PatternBindingSyntax) -> SyntaxVisitorContinueKind {
			guard
				rule.shouldFormat(node),
				let type = node.typeAnnotation?.type.trimmedDescription,
				let value = node.initializer?.value
			else { return .visitChildren }

			// `T(…)` or `T.init(…)`/`T.member(…)`.
			if let call = value.as(FunctionCallExprSyntax.self) {
				let callee: ExprSyntax = call.calledExpression
				if callee.trimmedDescription == type, callee.is(DeclReferenceExprSyntax.self) || callee.is(GenericSpecializationExprSyntax.self) {
					record(callee, .calleeToInit)
				} else if let member = callee.as(MemberAccessExprSyntax.self), member.base?.trimmedDescription == type {
					record(member, .dropBase)
				}
			} else if let member = value.as(MemberAccessExprSyntax.self), member.base?.trimmedDescription == type {
				record(member, .dropBase)
			}

			return .visitChildren
		}

		private func record(_ node: some SyntaxProtocol, _ edit: Edit) {
			rule.diagnose("\(TypeOnTheLeft.summary)", on: node)
			bases[node.id] = edit
		}
	}

	private final class Rewriter: SyntaxRewriter {
		let bases: [SyntaxIdentifier: Edit]

		init(bases: [SyntaxIdentifier: Edit]) {
			self.bases = bases
			super.init(viewMode: .sourceAccurate)
		}

		override func visit(_ node: DeclReferenceExprSyntax) -> ExprSyntax {
			guard bases[node.id] == .calleeToInit else { return super.visit(node) }
			return Self.implicitInit(replacing: node)
		}

		override func visit(_ node: GenericSpecializationExprSyntax) -> ExprSyntax {
			guard bases[node.id] == .calleeToInit else { return super.visit(node) }
			return Self.implicitInit(replacing: node)
		}

		override func visit(_ node: MemberAccessExprSyntax) -> ExprSyntax {
			let id: SyntaxIdentifier = node.id
			let visited: ExprSyntax = super.visit(node)
			guard bases[id] == .dropBase, var result = visited.as(MemberAccessExprSyntax.self), let base = result.base else { return visited }
			result.base = nil
			result.period.leadingTrivia = base.leadingTrivia
			return ExprSyntax(result)
		}

		private static func implicitInit(replacing node: some ExprSyntaxProtocol) -> ExprSyntax {
			ExprSyntax(
				MemberAccessExprSyntax(
					period: .periodToken(leadingTrivia: node.leadingTrivia),
					declName: DeclReferenceExprSyntax(baseName: .keyword(.`init`, trailingTrivia: node.trailingTrivia))
				)
			)
		}
	}
}
