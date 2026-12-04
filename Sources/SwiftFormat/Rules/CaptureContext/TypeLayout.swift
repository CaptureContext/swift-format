//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// A type's members come in a fixed order: operator implementations, stored properties,
/// initializers, computed properties, then methods.
///
/// Guide: type-layout (swift-style declarations › Type declarations).
///
/// ```swift
/// // ❌
/// public struct Download {
/// 	public func cancel() {}
///
/// 	public var url: URL
/// }
///
/// // ✅
/// public struct Download {
/// 	public var url: URL
///
/// 	public func cancel() {}
/// }
/// ```
///
/// The order, in a struct, class, enum, actor or extension body:
/// 1. Operator implementations (`static func ==`).
/// 2. Stored properties, `static` ones included.
/// 3. Initializers, and in classes the method overrides after them (`override func layout()`).
/// 4. Computed properties.
/// 5. Methods, `hash(into:)` first.
/// Nested types, type aliases, subscripts, `deinit` and `#if` blocks aren't placed. An enum
/// starts with its cases: any member before a case is reported. A class that isn't `final`,
/// `open`, or subclassed in the same file is reported too: whether it is meant for subclassing is
/// the author's call.
/// The order inside a group (plain before wrapped stored properties, access levels) is left to
/// the author.
///
/// A `@Feature` is left to tca-feature-layout, whose order puts `body`, a computed property,
/// before the helpers it uses.
///
/// Format: Moves the members into order, with the comments right above each one; a section mark
/// or a comment set off by a blank line stays in its place (see `MemberOrder`). With an `#if`
/// block among the members, the order is only reported.
///
/// The `autofix` parameter (see `Autofix`) picks the declarations whose members move: `struct`,
/// `enum`, `class`, `actor` and `extension`; all by default. `autofix:struct,enum` leaves classes
/// to their authors, who still get the warnings.
///
/// Lint: Reports a member that comes after one of a later group, an enum member before a case and
/// a class that may be subclassed.
@_spi(Rules)
public final class TypeLayout: SyntaxFormatRule {
	public override class var ruleName: String { "type-layout" }

	public static let summary: String = "Order members: operator implementations, stored properties, initializers, computed properties, then methods."

	public static let casesSummary: String = "Start an enum with its cases."

	public static let finalSummary: String = "Make the class `final`, unless it's meant for subclassing."

	/// The names this file inherits from, computed once per file.
	private var subclassed: (root: SyntaxIdentifier, names: Set<String>)? = nil

	private func inheritedNames(in root: Syntax) -> Set<String> {
		if let subclassed, subclassed.root == root.id { return subclassed.names }

		var names: Set<String> = []
		for token in root.tokens(viewMode: .sourceAccurate) {
			guard case .identifier = token.tokenKind else { continue }
			var ancestor: Syntax? = token.parent
			while let node = ancestor, !node.is(InheritedTypeSyntax.self), node.is(TypeSyntax.self) || node.is(GenericArgumentSyntax.self) || node.is(GenericArgumentClauseSyntax.self) || node.is(GenericArgumentListSyntax.self) {
				ancestor = node.parent
			}
			if ancestor?.is(InheritedTypeSyntax.self) == true { names.insert(token.text) }
		}

		subclassed = (root.id, names)
		return names
	}

	public override func visit(_ node: ClassDeclSyntax) -> DeclSyntax {
		let isFinalOrOpen: Bool = node.modifiers.contains { [.keyword(.final), .keyword(.open)].contains($0.name.tokenKind) }
		if !isFinalOrOpen, !inheritedNames(in: node.root).contains(node.name.text) {
			diagnose("\(Self.finalSummary)", on: node.classKeyword)
		}
		return super.visit(node)
	}

	public override func visit(_ node: EnumDeclSyntax) -> DeclSyntax {
		let members: [MemberBlockItemSyntax] = Array(node.memberBlock.members)
		if let lastCase = members.lastIndex(where: { $0.decl.is(EnumCaseDeclSyntax.self) }) {
			for member in members[..<lastCase] where !member.decl.is(EnumCaseDeclSyntax.self) && !member.decl.is(IfConfigDeclSyntax.self) {
				diagnose("\(Self.casesSummary)", on: member.decl)
			}
		}
		return super.visit(node)
	}

	public override func visit(_ node: MemberBlockSyntax) -> MemberBlockSyntax {
		guard
			node.parent?.is(ProtocolDeclSyntax.self) == false,
			node.parent?.as(StructDeclSyntax.self).map({ ArchitectureSupport.isFeature($0.attributes) }) != true
		else { return super.visit(node) }

		let isClass: Bool = node.parent?.is(ClassDeclSyntax.self) == true || node.parent?.is(ActorDeclSyntax.self) == true
		var highest: Double? = nil
		var isOrdered: Bool = true

		for member in node.members {
			guard let rank = Self.rank(of: member.decl, inClass: isClass) else { continue }

			if let highest, rank < highest {
				isOrdered = false
				diagnose("\(Self.summary)", on: member.decl)
			} else {
				highest = rank
			}
		}

		let visited: MemberBlockSyntax = super.visit(node)
		guard
			!isOrdered,
			shouldFormat(node),
			autofixes(Self.scope(of: node), at: node),
			let ordered = MemberOrder.ordered(
				visited.members,
				ranks: visited.members.map { Self.rank(of: $0.decl, inClass: isClass) }
			)
		else { return visited }

		return visited.with(\.members, ordered)
	}

	/// The `autofix` scope of a member block: the kind of declaration it belongs to.
	private static func scope(of node: MemberBlockSyntax) -> String {
		switch node.parent?.kind {
		case .structDecl?: "struct"
		case .enumDecl?: "enum"
		case .classDecl?: "class"
		case .actorDecl?: "actor"
		case .extensionDecl?: "extension"
		default: "other"
		}
	}

	/// Where a member goes, or nil for one this rule doesn't place.
	private static func rank(
		of decl: DeclSyntax,
		inClass: Bool
	) -> Double? {
		if let function = decl.as(FunctionDeclSyntax.self) {
			if case .binaryOperator = function.name.tokenKind { return 1 }
			if case .prefixOperator = function.name.tokenKind { return 1 }
			if case .postfixOperator = function.name.tokenKind { return 1 }
			if function.name.text == "==" || function.name.text == "<" { return 1 }
			if inClass, function.modifiers.contains(where: { $0.name.tokenKind == .keyword(.override) }) { return 3.5 }
			if function.name.text == "hash", function.signature.parameterClause.parameters.first?.firstName.text == "into" { return 5 }
			return 5.5
		}

		if decl.is(InitializerDeclSyntax.self) { return 3 }

		if let variable = decl.as(VariableDeclSyntax.self) {
			let isComputed: Bool = variable.bindings.contains { binding in
				guard let accessors = binding.accessorBlock else { return false }
				switch accessors.accessors {
				case .getter: return true
				case let .accessors(list):
					return list.contains { ![.keyword(.willSet), .keyword(.didSet)].contains($0.accessorSpecifier.tokenKind) }
				}
			}
			return isComputed ? 4 : 2
		}

		return nil
	}
}
