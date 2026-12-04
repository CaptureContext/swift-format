//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
//===----------------------------------------------------------------------===//

import SwiftParser
import SwiftSyntax

/// A struct has an explicit initializer taking every property, with the defaults there instead of
/// on the stored properties, and it assigns through `self`.
///
/// Guide: struct-initializers (swift-style declarations › Structs).
///
/// ```swift
/// // ❌
/// public struct Profile {
/// 	public var name: String = ""
/// }
///
/// // ✅
/// public struct Profile {
/// 	public var name: String
///
/// 	public init(name: String = "") {
/// 		self.name = name
/// 	}
/// }
/// ```
///
/// Checked for structs that aren't `private` or `fileprivate` and carry no macro attribute
/// (`@ObservableState`, `@DependencyClient`, … generate members). Among their stored instance
/// properties, these are left out: a property with a wrapper (`@SwiftUI.State` keeps its inline
/// default and stays out of the initializer; other wrappers own their storage too), a `let` with a
/// value (a constant, not a parameter), and a `private` or `fileprivate` one.
///
/// - Lint: a stored property with a default; a struct without an initializer of its own when a
///   property needs one; an initializer in an extension that assigns properties itself instead of
///   calling `self.init(…)`.
/// - Format: `name = value` at the top level of an initializer becomes `self.name = value` when
///   `name` is a stored property and nothing before it in the initializer declares that name
///   (`autofix` scope `self`).
/// - Format: a struct that relies on the memberwise initializer gets the one the compiler would
///   write, with the same access level, parameters, defaults and `@escaping` closures, after its
///   stored properties; the defaults move from the properties to the parameters (`autofix` scope
///   `memberwise`). It is written only when it can match: no property with a wrapper, `lazy` or a
///   pattern, and every type written or a literal's. An optional `var` defaults to `nil`, as in
///   the memberwise initializer. A property default in a struct that has an initializer stays a
///   warning: moving it means editing that initializer.
///
/// Both `autofix` scopes (see `Autofix`) are on by default.
@_spi(Rules)
public final class StructInitializers: SyntaxFormatRule {
	public override class var ruleName: String { "struct-initializers" }

	public static let defaultSummary: String = "Put the default in the initializer, not on the stored property."

	public static let memberwiseSummary: String = "Write the struct's initializer, taking every property, instead of relying on the memberwise one."

	public static let delegateSummary: String = "Call the designated initializer, `self.init(…)`, instead of assigning the properties again."

	public static let selfSummary: String = "Assign a property through `self`: `self.name = name`."

	public override func visit(_ node: SourceFileSyntax) -> SourceFileSyntax {
		let collector: StructInitializersCollector = .init(rule: self, tree: node)
		collector.walk(node)
		guard isRewriting, !collector.selfFixes.isEmpty || !collector.plans.isEmpty else { return node }
		return StructInitializersRewriter(fixes: collector.selfFixes, plans: collector.plans).visit(node)
	}

	/// One indentation level of the configuration.
	fileprivate var indentationUnit: String {
		switch context.configuration.indentation {
		case let .tabs(count): String(repeating: "\t", count: count)
		case let .spaces(count): String(repeating: " ", count: count)
		}
	}
}

/// The initializer a struct gets, and the defaults that move into it.
fileprivate struct MemberwisePlan {
	/// The index of the member the initializer follows.
	var after: Int

	var initializer: MemberBlockItemSyntax

	/// The bindings that lose their default, by member index, with the type each one is written
	/// with when it had none.
	var stripped: [Int: [Int: String?]]
}

extension MemberwisePlan {
	/// The plan for a struct without an initializer, or nil when the compiler's memberwise
	/// initializer can't be written out exactly.
	static func make(
		for node: StructDeclSyntax,
		unit: String
	) -> Self? {
		let members: [MemberBlockItemSyntax] = Array(node.memberBlock.members)
		var parameters: [(name: String, type: String, defaultValue: String?)] = []
		var stripped: [Int: [Int: String?]] = [:]
		var access: String = "internal"
		var last: Int? = nil

		for (memberIndex, member) in members.enumerated() {
			guard let property = member.decl.as(VariableDeclSyntax.self), property.isStoredInstanceProperty else { continue }
			last = memberIndex

			if property.hasWrapper { return nil }
			if property.modifiers.contains(where: { $0.name.tokenKind == .keyword(.lazy) }) { return nil }
			if property.modifiers.contains(where: { $0.name.tokenKind == .keyword(.private) && $0.detail == nil }) {
				access = "private"
			} else if access != "private", property.modifiers.contains(where: { $0.name.tokenKind == .keyword(.fileprivate) && $0.detail == nil }) {
				access = "fileprivate"
			}

			let bindings: [PatternBindingSyntax] = Array(property.bindings)
			for (bindingIndex, binding) in bindings.enumerated() {
				guard let name = binding.pattern.as(IdentifierPatternSyntax.self)?.identifier.text else { return nil }

				// A `let` with a value is a constant, not a parameter.
				if property.isLet, binding.initializer != nil { continue }

				let written: TypeSyntax? = binding.typeAnnotation?.type
					?? (binding.initializer == nil ? bindings[(bindingIndex + 1)...].lazy.compactMap(\.typeAnnotation?.type).first : nil)
				let inferred: String? = binding.initializer.flatMap { ExplicitPropertyType.literalType($0.value) }
				guard let type = written?.trimmedDescription ?? inferred else { return nil }

				var defaultValue: String? = binding.initializer?.value.trimmedDescription
				if defaultValue == nil, !property.isLet, Self.isOptional(written) {
					defaultValue = "nil"
				}
				if binding.initializer != nil {
					stripped[memberIndex, default: [:]][bindingIndex] = binding.typeAnnotation == nil ? .some(type) : .some(nil)
				}

				parameters.append((name, Self.isFunction(written) ? "@escaping \(type)" : type, defaultValue))
			}
		}

		guard let last, !parameters.isEmpty else { return nil }

		let indentation: String = Self.indentation(of: members[last])
		let list: String = parameters
			.map { "\($0.name): \($0.type)" + ($0.defaultValue.map { " = \($0)" } ?? "") }
			.joined(separator: ",\n\(indentation)\(unit)")
		let signature: String = parameters.count == 1
			? "\(access) init(\(list)) {"
			: "\(access) init(\n\(indentation)\(unit)\(list)\n\(indentation)) {"
		let body: String = parameters
			.map { "\(indentation)\(unit)self.\($0.name) = \($0.name)" }
			.joined(separator: "\n")
		let source: String = "\(signature)\n\(body)\n\(indentation)}"

		guard let initializer = Parser.parse(source: source).statements.first?.item.as(InitializerDeclSyntax.self) else { return nil }

		return .init(
			after: last,
			initializer: MemberBlockItemSyntax(decl: DeclSyntax(initializer).with(\.leadingTrivia, Trivia(pieces: [.newlines(2)] + Self.indentationPieces(of: members[last])))),
			stripped: stripped
		)
	}

	private static func isOptional(_ type: TypeSyntax?) -> Bool {
		guard let type else { return false }
		if type.is(OptionalTypeSyntax.self) || type.is(ImplicitlyUnwrappedOptionalTypeSyntax.self) { return true }
		return type.as(IdentifierTypeSyntax.self)?.name.text == "Optional"
	}

	private static func isFunction(_ type: TypeSyntax?) -> Bool {
		guard let type else { return false }
		if type.is(FunctionTypeSyntax.self) { return true }
		return type.as(AttributedTypeSyntax.self)?.baseType.is(FunctionTypeSyntax.self) == true
	}

	private static func indentationPieces(of member: MemberBlockItemSyntax) -> [TriviaPiece] {
		Array(member.leadingTrivia.reversed().prefix { $0.isSpaceOrTab }.reversed())
	}

	private static func indentation(of member: MemberBlockItemSyntax) -> String {
		Trivia(pieces: indentationPieces(of: member)).description
	}
}

extension VariableDeclSyntax {
	/// A stored instance property: no `static` or `class`, no accessor that computes it.
	fileprivate var isStoredInstanceProperty: Bool {
		guard !modifiers.contains(where: { [.keyword(.static), .keyword(.class)].contains($0.name.tokenKind) }) else { return false }
		return bindings.allSatisfy { binding in
			guard let accessors = binding.accessorBlock else { return true }
			switch accessors.accessors {
			case .getter: return false
			case let .accessors(list):
				return list.allSatisfy { [.keyword(.willSet), .keyword(.didSet)].contains($0.accessorSpecifier.tokenKind) }
			}
		}
	}

	fileprivate var hasWrapper: Bool {
		attributes.contains { if case .attribute = $0 { return true } else { return false } }
	}

	fileprivate var isPrivate: Bool {
		modifiers.contains { [.keyword(.private), .keyword(.fileprivate)].contains($0.name.tokenKind) && $0.detail == nil }
	}

	fileprivate var isLet: Bool { bindingSpecifier.tokenKind == .keyword(.let) }
}

private final class StructInitializersCollector: SyntaxVisitor {
	let rule: StructInitializers
	let tree: SourceFileSyntax
	var selfFixes: Set<SyntaxIdentifier> = []
	var plans: [SyntaxIdentifier: MemberwisePlan] = [:]

	init(rule: StructInitializers, tree: SourceFileSyntax) {
		self.rule = rule
		self.tree = tree
		super.init(viewMode: .sourceAccurate)
	}

	/// Attributes that aren't macros: a struct with any other capitalized attribute is skipped.
	private static let plainAttributes: Set<String> = ["MainActor", "frozen", "usableFromInline", "available", "preconcurrency", "dynamicMemberLookup", "propertyWrapper", "resultBuilder"]

	override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
		let properties: [VariableDeclSyntax] = node.memberBlock.members.compactMap { $0.decl.as(VariableDeclSyntax.self) }.filter(\.isStoredInstanceProperty)

		// `self.` fixes apply to any struct's initializers.
		let names: Set<String> = Set(properties.flatMap { $0.bindings.compactMap { $0.pattern.as(IdentifierPatternSyntax.self)?.identifier.text } })
		for initializer in node.memberBlock.members.compactMap({ $0.decl.as(InitializerDeclSyntax.self) }) {
			collectSelfFixes(in: initializer, properties: names)
		}

		guard
			rule.shouldFormat(node),
			!node.modifiers.contains(where: { [.keyword(.private), .keyword(.fileprivate)].contains($0.name.tokenKind) }),
			!node.attributes.contains(where: { element in
				guard case let .attribute(attribute) = element else { return false }
				let name: String = attribute.attributeName.trimmedDescription
				return name.first?.isUppercase == true && !Self.plainAttributes.contains(name)
			})
		else { return .visitChildren }

		let checked: [VariableDeclSyntax] = properties.filter { !$0.hasWrapper && !$0.isPrivate }

		for property in checked where !property.isLet {
			for binding in property.bindings where binding.initializer != nil {
				rule.diagnose("\(StructInitializers.defaultSummary)", on: binding.pattern)
			}
		}

		// A property the initializer has to take: one without a value, or a `var` with a default.
		let needsInitializer: Bool = checked.contains { property in
			property.bindings.contains { $0.initializer == nil } || !property.isLet
		}
		if needsInitializer, !hasInitializer(node) {
			rule.diagnose("\(StructInitializers.memberwiseSummary)", on: node.name)
			if rule.autofixes("memberwise", at: node), let plan = MemberwisePlan.make(for: node, unit: rule.indentationUnit) {
				plans[node.id] = plan
			}
		}

		return .visitChildren
	}

	override func visit(_ node: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind {
		guard rule.shouldFormat(node) else { return .visitChildren }

		for initializer in node.memberBlock.members.compactMap({ $0.decl.as(InitializerDeclSyntax.self) }) {
			guard let body = initializer.body else { continue }
			let text: String = body.statements.description
			let delegates: Bool = text.contains("self.init(") || text.contains("self.init{") || text.contains("self = ")
			let assignsProperties: Int = body.statements.count { item in
				Self.assignedName(in: item, throughSelf: true) != nil
			}
			if !delegates, assignsProperties >= 2 {
				rule.diagnose("\(StructInitializers.delegateSummary)", on: initializer.initKeyword)
			}
		}

		return .visitChildren
	}

	/// Whether the struct, or an extension of it in this file, declares an initializer.
	private func hasInitializer(_ node: StructDeclSyntax) -> Bool {
		if node.memberBlock.members.contains(where: { $0.decl.is(InitializerDeclSyntax.self) }) { return true }

		let name: String = node.name.text
		return tree.statements.contains { item in
			guard let extensionDecl = item.item.as(ExtensionDeclSyntax.self), extensionDecl.extendedType.trimmedDescription == name else { return false }
			return extensionDecl.memberBlock.members.contains { $0.decl.is(InitializerDeclSyntax.self) }
		}
	}

	/// The property `item` assigns: `self.name = …` when `throughSelf`, `name = …` otherwise.
	private static func assignedName(
		in item: CodeBlockItemSyntax,
		throughSelf: Bool
	) -> TokenSyntax? {
		guard
			let sequence = item.item.as(ExprSyntax.self)?.as(InfixOperatorExprSyntax.self),
			sequence.operator.is(AssignmentExprSyntax.self)
		else { return nil }

		if throughSelf {
			guard
				let member = sequence.leftOperand.as(MemberAccessExprSyntax.self),
				member.base?.as(DeclReferenceExprSyntax.self)?.baseName.tokenKind == .keyword(.self)
			else { return nil }
			return member.declName.baseName
		}

		return sequence.leftOperand.as(DeclReferenceExprSyntax.self)?.baseName
	}

	/// `name = …` at the top level of an initializer, where `name` is a stored property and no
	/// parameter or earlier local declaration takes that name.
	private func collectSelfFixes(
		in initializer: InitializerDeclSyntax,
		properties: Set<String>
	) {
		guard rule.shouldFormat(initializer), let body = initializer.body else { return }

		var shadowed: Set<String> = Set(initializer.signature.parameterClause.parameters.map { ($0.secondName ?? $0.firstName).text })

		for item in body.statements {
			if let variable = item.item.as(VariableDeclSyntax.self) {
				for binding in variable.bindings {
					for token in binding.pattern.tokens(viewMode: .sourceAccurate) where token.tokenKind.isIdentifier {
						shadowed.insert(token.text)
					}
				}
				continue
			}

			guard
				let name = Self.assignedName(in: item, throughSelf: false),
				properties.contains(name.text),
				!shadowed.contains(name.text),
				let sequence = item.item.as(InfixOperatorExprSyntax.self)
			else { continue }

			rule.diagnose("\(StructInitializers.selfSummary)", on: name)
			if rule.autofixes("self", at: name) {
				selfFixes.insert(sequence.leftOperand.id)
			}
		}
	}
}

extension TokenKind {
	fileprivate var isIdentifier: Bool {
		if case .identifier = self { return true }
		return false
	}
}

private final class StructInitializersRewriter: SyntaxRewriter {
	let fixes: Set<SyntaxIdentifier>
	let plans: [SyntaxIdentifier: MemberwisePlan]

	init(
		fixes: Set<SyntaxIdentifier>,
		plans: [SyntaxIdentifier: MemberwisePlan]
	) {
		self.fixes = fixes
		self.plans = plans
		super.init(viewMode: .sourceAccurate)
	}

	override func visit(_ node: StructDeclSyntax) -> DeclSyntax {
		let plan: MemberwisePlan? = plans[node.id]
		let visited: DeclSyntax = super.visit(node)
		guard let plan, var result = visited.as(StructDeclSyntax.self) else { return visited }

		var members: [MemberBlockItemSyntax] = Array(result.memberBlock.members)
		for (memberIndex, bindings) in plan.stripped {
			guard var property = members[memberIndex].decl.as(VariableDeclSyntax.self) else { continue }
			property.bindings = PatternBindingListSyntax(property.bindings.enumerated().map { index, binding in
				guard let type = bindings[index] else { return binding }
				return Self.withoutDefault(binding, type: type)
			})
			members[memberIndex] = members[memberIndex].with(\.decl, DeclSyntax(property))
		}
		members.insert(plan.initializer, at: plan.after + 1)

		result.memberBlock.members = MemberBlockItemListSyntax(members)
		return DeclSyntax(result)
	}

	/// `name: Type = value` as `name: Type`; `name = value` as `name: Type`, with `inferred`.
	private static func withoutDefault(
		_ binding: PatternBindingSyntax,
		type inferred: String?
	) -> PatternBindingSyntax {
		var result: PatternBindingSyntax = binding.with(\.initializer, nil)
		// A space before observers, nothing before the end of the line or a comma.
		let trailing: Trivia = binding.accessorBlock == nil ? [] : .space

		if let inferred {
			result.pattern = result.pattern.with(\.trailingTrivia, [])
			result.typeAnnotation = TypeAnnotationSyntax(
				colon: .colonToken(trailingTrivia: .space),
				type: TypeSyntax(IdentifierTypeSyntax(name: .identifier(inferred, trailingTrivia: trailing)))
			)
		} else if let annotation = result.typeAnnotation {
			result.typeAnnotation = annotation.with(\.type, annotation.type.with(\.trailingTrivia, trailing))
		}
		return result
	}

	override func visit(_ node: DeclReferenceExprSyntax) -> ExprSyntax {
		guard fixes.contains(node.id) else { return super.visit(node) }

		return ExprSyntax(
			MemberAccessExprSyntax(
				base: DeclReferenceExprSyntax(baseName: .keyword(.self, leadingTrivia: node.leadingTrivia)),
				period: .periodToken(),
				declName: node.with(\.leadingTrivia, [])
			)
		)
	}
}
