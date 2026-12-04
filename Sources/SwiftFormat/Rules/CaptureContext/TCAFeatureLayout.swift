//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// Lay a `@Feature` out in one order: stored properties, `@Dependency` properties, `init`, `State`,
/// `Action`, `body`, then helpers. Its stored properties are private, and a nested feature lives in
/// an extension.
///
/// Guide: tca-feature-layout (swift-composable-architecture). Project-specific, so opt-in.
///
/// ```swift
/// // ⚠️
/// @Feature
/// public struct SettingsFeature {
/// 	public init() {}
///
/// 	@Dependency(\.profileClient)
/// 	private var profileClient
/// }
/// ```
///
/// Some members keep their place, since the order says nothing about them: `typealias State` and
/// `typealias Action`, which name the parent domain a local feature shares and read first; static
/// members; nested types other than `State` and `Action`; macro expansions. A stored property
/// after `body` is a helper the body needs, such as a formatter, when only helpers follow `body`.
/// An enum feature has no members to order.
///
/// Format: Moves the members into order, with the comments right above each one; a section mark
/// or a comment set off by a blank line stays in its place (see `MemberOrder`). With an `#if`
/// block among the members, the order is only reported. `autofix:false` (see `Autofix`) turns the
/// move off and keeps the warning.
///
/// Lint: Reports the first member out of order, each stored property that isn't private, and each
/// nested feature. Access levels and nested features are the author's to change.
@_spi(Rules)
public final class TCAFeatureLayout: SyntaxFormatRule {
	public override class var ruleName: String { "tca-feature-layout" }

	public override class var isOptIn: Bool { true }

	public static let summary: String = "Lay a feature out as stored properties, `@Dependency` properties, `init`, `State`, `Action`, `body`, then helpers."

	/// A member's place in the order.
	private enum Slot: Int, Comparable {
		case storedProperty
		case dependency
		case initializer
		case state
		case action
		case body
		case helper

		static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

		var name: String {
			switch self {
			case .storedProperty: "stored properties"
			case .dependency: "`@Dependency` properties"
			case .initializer: "`init`"
			case .state: "`State`"
			case .action: "`Action`"
			case .body: "`body`"
			case .helper: "helpers"
			}
		}
	}

	public override func visit(_ node: StructDeclSyntax) -> DeclSyntax {
		guard ArchitectureSupport.isFeature(node.attributes) else { return super.visit(node) }

		let members: MemberBlockItemListSyntax = node.memberBlock.members
		let slots: [Slot?] = Self.slots(of: members)

		var latest: Slot? = nil
		var isOrdered: Bool = true

		for (member, slot) in zip(members, slots) {
			let decl: DeclSyntax = member.decl

			if let nested = Self.nestedFeature(decl) {
				diagnose(
					"Declare `\(nested.text)` in an extension of `\(node.name.text)`, not inside it.",
					on: nested
				)
			}

			if let variable = decl.as(VariableDeclSyntax.self), Self.isStored(variable), !Self.isPrivate(variable.modifiers) {
				let name: String = variable.bindings.first?.pattern.trimmedDescription ?? "property"
				diagnose("Make `\(name)` private: a feature's properties are for its own handlers.", on: variable.bindingSpecifier)
			}

			guard let slot else { continue }

			if let latest, slot < latest, isOrdered {
				isOrdered = false
				diagnose(
					"Move \(slot.name) above \(latest.name): \(Self.summary.prefix(1).lowercased())\(Self.summary.dropFirst())",
					on: Self.anchor(of: decl)
				)
			}

			latest = max(latest ?? slot, slot)
		}

		let visited: StructDeclSyntax = super.visit(node).as(StructDeclSyntax.self) ?? node
		guard
			!isOrdered,
			shouldFormat(node),
			autofixes(at: node),
			let ordered = MemberOrder.ordered(
				visited.memberBlock.members,
				ranks: Self.slots(of: visited.memberBlock.members).map { $0.map { Double($0.rawValue) } }
			)
		else { return DeclSyntax(visited) }

		return DeclSyntax(visited.with(\.memberBlock.members, ordered))
	}

	/// Each member's place in the order, nil for one the order says nothing about.
	///
	/// A stored property after `body` is a helper the body needs, such as a formatter, when only
	/// helpers follow `body`. Otherwise the members are in no particular order, and it is one of the
	/// feature's stored properties.
	private static func slots(of members: MemberBlockItemListSyntax) -> [Slot?] {
		var slots: [Slot?] = members.map { Self.slot(of: $0.decl) }
		guard let body = slots.firstIndex(of: .body) else { return slots }

		let tail: ArraySlice<Slot?> = slots[(body + 1)...]
		guard tail.allSatisfy({ $0 == nil || $0 == .storedProperty || $0 == .helper }) else { return slots }

		for index in tail.indices where slots[index] == .storedProperty {
			slots[index] = .helper
		}
		return slots
	}

	private static func slot(of decl: DeclSyntax) -> Slot? {
		if decl.is(InitializerDeclSyntax.self) { return .initializer }
		if decl.is(FunctionDeclSyntax.self) || decl.is(SubscriptDeclSyntax.self) { return .helper }

		if let variable = decl.as(VariableDeclSyntax.self) {
			// Static members belong to the type, not to the feature's layout.
			if variable.modifiers.contains(where: { [.keyword(.static), .keyword(.class)].contains($0.name.tokenKind) }) {
				return nil
			}
			let name: String? = variable.bindings.first?.pattern.as(IdentifierPatternSyntax.self)?.identifier.text
			if name == "body" {
				return .body
			}
			if Self.hasAttribute("Dependency", variable.attributes) { return .dependency }
			if Self.isStored(variable) { return .storedProperty }
			return .helper
		}

		switch Self.typeName(of: decl) {
		case "State": return .state
		case "Action": return .action
		default: return nil
		}
	}

	private static func typeName(of decl: DeclSyntax) -> String? {
		if let type = decl.as(StructDeclSyntax.self) { return type.name.text }
		if let type = decl.as(EnumDeclSyntax.self) { return type.name.text }
		if let type = decl.as(ClassDeclSyntax.self) { return type.name.text }
		return nil
	}

	private static func nestedFeature(_ decl: DeclSyntax) -> TokenSyntax? {
		if let type = decl.as(StructDeclSyntax.self), ArchitectureSupport.isFeature(type.attributes) { return type.name }
		if let type = decl.as(EnumDeclSyntax.self), ArchitectureSupport.isFeature(type.attributes) { return type.name }
		return nil
	}

	/// A property without accessors, or with only observers, and not `static`.
	private static func isStored(_ variable: VariableDeclSyntax) -> Bool {
		guard !variable.modifiers.contains(where: { [.keyword(.static), .keyword(.class)].contains($0.name.tokenKind) })
		else { return false }

		return variable.bindings.allSatisfy { binding in
			switch binding.accessorBlock?.accessors {
			case nil:
				true

			case .getter:
				false

			case let .accessors(accessors):
				accessors.allSatisfy { [.keyword(.willSet), .keyword(.didSet)].contains($0.accessorSpecifier.tokenKind) }
			}
		}
	}

	private static func isPrivate(_ modifiers: DeclModifierListSyntax) -> Bool {
		modifiers.contains { [.keyword(.private), .keyword(.fileprivate)].contains($0.name.tokenKind) && $0.detail == nil }
	}

	private static func hasAttribute(_ name: String, _ attributes: AttributeListSyntax) -> Bool {
		attributes.contains { element in
			guard let attribute = element.as(AttributeSyntax.self) else { return false }
			return ArchitectureSupport.attributeName(attribute) == name
		}
	}

	/// Where to report a member: its name, or its keyword when it has none.
	private static func anchor(of decl: DeclSyntax) -> Syntax {
		if let initializer = decl.as(InitializerDeclSyntax.self) { return Syntax(initializer.initKeyword) }
		if let function = decl.as(FunctionDeclSyntax.self) { return Syntax(function.name) }
		if let variable = decl.as(VariableDeclSyntax.self), let pattern = variable.bindings.first?.pattern { return Syntax(pattern) }
		if let type = decl.as(StructDeclSyntax.self) { return Syntax(type.name) }
		if let type = decl.as(EnumDeclSyntax.self) { return Syntax(type.name) }
		if let type = decl.as(ClassDeclSyntax.self) { return Syntax(type.name) }
		if let type = decl.as(TypeAliasDeclSyntax.self) { return Syntax(type.name) }
		return Syntax(decl)
	}
}
