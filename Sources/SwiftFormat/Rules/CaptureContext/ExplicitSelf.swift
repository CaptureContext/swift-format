//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
//===----------------------------------------------------------------------===//

import SwiftParser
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
///   (`backgroundColor = …`, `layer.cornerRadius = 8`). Struct initializers are
///   `struct-initializers`'.
/// - Format: such a name gets `self.` when the type declares it as an instance property, in its
///   body or in an extension in the file (`autofix` scope `qualify`). Any other name may be a
///   global or an inherited property, which syntax can't tell, so it stays a warning.
/// - Format: `self.` is removed in a struct's methods and computed properties (not its
///   initializers) when nothing in the function declares the member's name: `self.items` becomes
///   `items`. `self` alone, `self.init`, `self = …`, a member named with a keyword
///   (`self.extension`), and a member named like an accessor (`self.set`) that starts a getter's
///   body stay (`autofix` scope `drop`).
///
/// Both `autofix` scopes (see `Autofix`) are on by default.
/// Anywhere else, the guide follows the project's convention and nothing is checked.
@_spi(Rules)
public final class ExplicitSelf: SyntaxFormatRule {
	public override class var ruleName: String { "explicit-self" }

	public static let qualifySummary: String = "Qualify the member with `self` next to a `super` call or in an initializer."

	public static let dropSummary: String = "Leave `self` out in a struct."

	public override func visit(_ node: SourceFileSyntax) -> SourceFileSyntax {
		let collector: ExplicitSelfCollector = .init(rule: self)
		collector.walk(node)
		guard isRewriting, !collector.drops.isEmpty || !collector.qualifies.isEmpty else { return node }
		return ExplicitSelfRewriter(drops: collector.drops, qualifies: collector.qualifies).visit(node)
	}

	/// Whether `name` reads as a reference on its own. After `self.` a keyword is a plain name
	/// (`self.extension`, `self.default`); alone it isn't, so its `self.` stays.
	internal static func isPlainName(_ name: String) -> Bool {
		guard let item = Parser.parse(source: name).statements.first?.item, item.trimmedDescription == name else { return false }
		return item.as(ExprSyntax.self)?.as(DeclReferenceExprSyntax.self).map { reference in
			if case .identifier = reference.baseName.tokenKind { return true }
			return false
		} ?? false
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
	var qualifies: Set<SyntaxIdentifier> = []

	init(rule: ExplicitSelf) {
		self.rule = rule
		super.init(viewMode: .sourceAccurate)
	}

	override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
		guard let body = node.body, rule.shouldFormat(node) else { return .visitChildren }

		if Self.callsSuper(body) {
			reportBareAssignments(in: body, of: node, declared: ExplicitSelf.declaredNames(in: body, parameters: node.signature.parameterClause))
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

		reportBareAssignments(in: body, of: node, declared: ExplicitSelf.declaredNames(in: body, parameters: node.signature.parameterClause))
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
		of function: some SyntaxProtocol,
		declared: Set<String>
	) {
		let properties: Set<String> = Self.instanceProperties(around: function)

		for item in body.statements {
			guard
				let assignment = item.item.as(InfixOperatorExprSyntax.self),
				assignment.operator.is(AssignmentExprSyntax.self),
				let root = Self.bareRoot(of: assignment.leftOperand),
				root.baseName.text.first?.isUppercase != true,
				!declared.contains(root.baseName.text)
			else { continue }

			rule.diagnose("\(ExplicitSelf.qualifySummary)", on: root)
			if properties.contains(root.baseName.text), rule.autofixes("qualify", at: root) {
				qualifies.insert(root.id)
			}
		}
	}

	/// The instance properties of the type a function belongs to: those its declaration and its
	/// extensions in this file declare.
	private static func instanceProperties(around function: some SyntaxProtocol) -> Set<String> {
		guard let container = enclosingType(of: function) else { return [] }

		let typeName: String? = container.as(ClassDeclSyntax.self)?.name.text
			?? container.as(StructDeclSyntax.self)?.name.text
			?? container.as(EnumDeclSyntax.self)?.name.text
			?? container.as(ActorDeclSyntax.self)?.name.text
			?? container.as(ExtensionDeclSyntax.self)?.extendedType.trimmedDescription
		guard let typeName, let file = container.root.as(SourceFileSyntax.self) else { return [] }

		let finder: TypeBodyFinder = .init(name: typeName)
		finder.walk(file)
		let blocks: [MemberBlockSyntax] = finder.blocks

		var names: Set<String> = []
		for block in blocks {
			for member in block.members {
				guard
					let variable = member.decl.as(VariableDeclSyntax.self),
					!variable.modifiers.contains(where: { [.keyword(.static), .keyword(.class)].contains($0.name.tokenKind) })
				else { continue }
				for binding in variable.bindings {
					if let name = binding.pattern.as(IdentifierPatternSyntax.self)?.identifier.text { names.insert(name) }
				}
			}
		}
		return names
	}

	/// Whether dropping `self.` would leave a getter starting with an accessor's name: in
	/// `var count: Int { self.set.count }`, `{ set.count }` declares a setter. A lone `get` block
	/// counts too, since `use-single-line-property-getter` unwraps it into the implicit getter.
	private static func opensGetterBody(_ access: MemberAccessExprSyntax) -> Bool {
		guard CodeBlockItemListSyntax.accessorIntroducers.contains(access.declName.baseName.text) else { return false }

		for ancestor in sequence(first: Syntax(access), next: \.parent) {
			guard let statements = ancestor.as(CodeBlockItemListSyntax.self) else { continue }
			let isGetterBody: Bool = statements.parent?.is(AccessorBlockSyntax.self) == true
				|| statements.parent?.parent?.as(AccessorDeclSyntax.self)?.accessorSpecifier.tokenKind == .keyword(.get)
			return isGetterBody && statements.firstToken(viewMode: .sourceAccurate)?.id == access.firstToken(viewMode: .sourceAccurate)?.id
		}
		return false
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
				ExplicitSelf.isPlainName(name),
				access.base?.leadingTrivia.hasAnyComments != true,
				!Self.opensGetterBody(access)
			else { continue }

			rule.diagnose("\(ExplicitSelf.dropSummary)", on: access)
			if rule.autofixes("drop", at: access) {
				drops.insert(access.id)
			}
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

/// The bodies of a type's declaration and extensions, by the type's name.
private final class TypeBodyFinder: SyntaxVisitor {
	let name: String
	var blocks: [MemberBlockSyntax] = []

	init(name: String) {
		self.name = name
		super.init(viewMode: .sourceAccurate)
	}

	override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
		if node.name.text == name { blocks.append(node.memberBlock) }
		return .visitChildren
	}

	override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
		if node.name.text == name { blocks.append(node.memberBlock) }
		return .visitChildren
	}

	override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind {
		if node.name.text == name { blocks.append(node.memberBlock) }
		return .visitChildren
	}

	override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind {
		if node.name.text == name { blocks.append(node.memberBlock) }
		return .visitChildren
	}

	override func visit(_ node: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind {
		if node.extendedType.trimmedDescription == name { blocks.append(node.memberBlock) }
		return .visitChildren
	}
}

private final class ExplicitSelfRewriter: SyntaxRewriter {
	let drops: Set<SyntaxIdentifier>
	let qualifies: Set<SyntaxIdentifier>

	init(
		drops: Set<SyntaxIdentifier>,
		qualifies: Set<SyntaxIdentifier>
	) {
		self.drops = drops
		self.qualifies = qualifies
		super.init(viewMode: .sourceAccurate)
	}

	override func visit(_ node: DeclReferenceExprSyntax) -> ExprSyntax {
		guard qualifies.contains(node.id) else { return super.visit(node) }

		return ExprSyntax(
			MemberAccessExprSyntax(
				base: DeclReferenceExprSyntax(baseName: .keyword(.self, leadingTrivia: node.leadingTrivia)),
				period: .periodToken(),
				declName: node.with(\.leadingTrivia, [])
			)
		)
	}

	override func visit(_ node: MemberAccessExprSyntax) -> ExprSyntax {
		guard drops.contains(node.id), let base = node.base else { return super.visit(node) }
		return ExprSyntax(node.declName.with(\.leadingTrivia, base.leadingTrivia))
	}
}
