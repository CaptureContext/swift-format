//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// `self` marks the members a method sets next to a `super` call, and the stored properties an
/// initializer sets; elsewhere in a struct it is left out.
///
/// Guide: explicit-self (swift-style control-flow › Self).
///
/// ```swift
/// // ⚠️
/// override func _init() {
/// 	super._init()
/// 	backgroundColor = .systemBackground
/// }
///
/// // ❌ in a struct
/// func visibleItems() -> [Item] {
/// 	self.items.filter { self.isVisible($0) }
/// }
///
/// // ✅
/// func visibleItems() -> [Item] {
/// 	items.filter { isVisible($0) }
/// }
/// ```
///
/// - Lint: an assignment at the top level of a method that calls `super`, or of an initializer
///   outside a struct, whose target starts with a bare name that no parameter or local declares
///   (`backgroundColor = …`, `layer.cornerRadius = 8`). Syntax can't tell a member from a global
///   or an inherited property, so `self.` isn't added. Struct initializers are
///   `struct-initializers`'.
/// - Format: `self.` is removed in a struct's methods and computed properties (not its
///   initializers) when nothing in the function declares the member's name: `self.items` becomes
///   `items`. `self` alone, `self.init` and `self = …` stay.
/// Anywhere else, the guide follows the project's convention and nothing is checked.
@_spi(Rules)
public final class ExplicitSelf: SyntaxFormatRule {
	public override class var ruleName: String { "explicit-self" }

	public static let qualifySummary: String = "Qualify the member with `self` next to a `super` call or in an initializer."

	public static let dropSummary: String = "Leave `self` out in a struct."

	public override func visit(_ node: SourceFileSyntax) -> SourceFileSyntax {
		let collector: ExplicitSelfCollector = .init(rule: self)
		collector.walk(node)
		guard isRewriting, !collector.drops.isEmpty else { return node }
		return ExplicitSelfRewriter(drops: collector.drops).visit(node)
	}

	/// Every name the function declares: its parameters, and any binding, closure parameter or
	/// loop variable inside it.
	internal static func declaredNames(
		in body: some SyntaxProtocol,
		parameters: FunctionParameterClauseSyntax?
	) -> Set<String> {
		var names: Set<String> = Set(parameters?.parameters.map { ($0.secondName ?? $0.firstName).text } ?? [])

		let finder: DeclaredNameFinder = .init(viewMode: .sourceAccurate)
		finder.walk(body)
		names.formUnion(finder.names)
		return names
	}
}

private final class ExplicitSelfCollector: SyntaxVisitor {
	let rule: ExplicitSelf
	var drops: Set<SyntaxIdentifier> = []

	init(rule: ExplicitSelf) {
		self.rule = rule
		super.init(viewMode: .sourceAccurate)
	}

	override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
		guard let body = node.body, rule.shouldFormat(node) else { return .visitChildren }

		if Self.callsSuper(body) {
			reportBareAssignments(in: body, declared: ExplicitSelf.declaredNames(in: body, parameters: node.signature.parameterClause))
		}

		if Self.enclosingType(of: node)?.is(StructDeclSyntax.self) == true {
			collectDrops(in: body, declared: ExplicitSelf.declaredNames(in: body, parameters: node.signature.parameterClause))
		}

		return .visitChildren
	}

	override func visit(_ node: InitializerDeclSyntax) -> SyntaxVisitorContinueKind {
		guard
			let body = node.body,
			rule.shouldFormat(node),
			Self.enclosingType(of: node)?.is(StructDeclSyntax.self) != true
		else { return .visitChildren }

		reportBareAssignments(in: body, declared: ExplicitSelf.declaredNames(in: body, parameters: node.signature.parameterClause))
		return .visitChildren
	}

	override func visit(_ node: PatternBindingSyntax) -> SyntaxVisitorContinueKind {
		// A struct's computed property.
		guard
			let accessors = node.accessorBlock,
			rule.shouldFormat(node),
			let variable = node.parent?.parent?.as(VariableDeclSyntax.self),
			Self.enclosingType(of: variable)?.is(StructDeclSyntax.self) == true
		else { return .visitChildren }

		collectDrops(in: accessors, declared: ExplicitSelf.declaredNames(in: accessors, parameters: nil))
		return .visitChildren
	}

	/// The type whose body holds the declaration directly.
	private static func enclosingType(of node: some SyntaxProtocol) -> Syntax? {
		guard
			let item = node.parent?.as(MemberBlockItemSyntax.self),
			let block = item.parent?.parent?.as(MemberBlockSyntax.self)
		else { return nil }
		return block.parent
	}

	private static func callsSuper(_ body: CodeBlockSyntax) -> Bool {
		body.tokens(viewMode: .sourceAccurate).contains { $0.tokenKind == .keyword(.super) }
	}

	/// The name an assignment's target starts with, when it is bare.
	private static func bareRoot(of target: ExprSyntax) -> DeclReferenceExprSyntax? {
		var current: ExprSyntax = target
		while let member = current.as(MemberAccessExprSyntax.self), let base = member.base { current = base }
		while let subscriptCall = current.as(SubscriptCallExprSyntax.self) { current = subscriptCall.calledExpression }
		guard let reference = current.as(DeclReferenceExprSyntax.self), case .identifier = reference.baseName.tokenKind else { return nil }
		return reference
	}

	private func reportBareAssignments(
		in body: CodeBlockSyntax,
		declared: Set<String>
	) {
		for item in body.statements {
			guard
				let assignment = item.item.as(InfixOperatorExprSyntax.self),
				assignment.operator.is(AssignmentExprSyntax.self),
				let root = Self.bareRoot(of: assignment.leftOperand),
				root.baseName.text.first?.isUppercase != true,
				!declared.contains(root.baseName.text)
			else { continue }

			rule.diagnose("\(ExplicitSelf.qualifySummary)", on: root)
		}
	}

	private func collectDrops(
		in body: some SyntaxProtocol,
		declared: Set<String>
	) {
		let finder: SelfAccessFinder = .init(viewMode: .sourceAccurate)
		finder.walk(body)

		for access in finder.found {
			let name: String = access.declName.baseName.text
			guard
				case .identifier = access.declName.baseName.tokenKind,
				!declared.contains(name),
				access.base?.leadingTrivia.hasAnyComments != true
			else { continue }

			rule.diagnose("\(ExplicitSelf.dropSummary)", on: access)
			drops.insert(access.id)
		}
	}
}

private final class DeclaredNameFinder: SyntaxVisitor {
	var names: Set<String> = []

	override func visit(_ node: IdentifierPatternSyntax) -> SyntaxVisitorContinueKind {
		names.insert(node.identifier.text)
		return .visitChildren
	}

	override func visit(_ node: ClosureShorthandParameterSyntax) -> SyntaxVisitorContinueKind {
		names.insert(node.name.text)
		return .visitChildren
	}

	override func visit(_ node: ClosureParameterSyntax) -> SyntaxVisitorContinueKind {
		names.insert((node.secondName ?? node.firstName).text)
		return .visitChildren
	}
}

/// `self.member` accesses, outside nested types, which have their own `self`.
private final class SelfAccessFinder: SyntaxVisitor {
	var found: [MemberAccessExprSyntax] = []

	override func visit(_ node: MemberAccessExprSyntax) -> SyntaxVisitorContinueKind {
		if node.base?.as(DeclReferenceExprSyntax.self)?.baseName.tokenKind == .keyword(.self) { found.append(node) }
		return .visitChildren
	}

	override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind { .skipChildren }
	override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind { .skipChildren }
	override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind { .skipChildren }
	override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind { .skipChildren }
}

private final class ExplicitSelfRewriter: SyntaxRewriter {
	let drops: Set<SyntaxIdentifier>

	init(drops: Set<SyntaxIdentifier>) {
		self.drops = drops
		super.init(viewMode: .sourceAccurate)
	}

	override func visit(_ node: MemberAccessExprSyntax) -> ExprSyntax {
		guard drops.contains(node.id), let base = node.base else { return super.visit(node) }
		return ExprSyntax(node.declName.with(\.leadingTrivia, base.leadingTrivia))
	}
}
