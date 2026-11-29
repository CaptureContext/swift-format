//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// In a general-purpose package, public functions are `@inlinable`, and the internal members their
/// bodies use are `@usableFromInline`.
///
/// Guide: inlinable-public-api (swift-style declarations › General rules).
///
/// ```swift
/// // ⚠️
/// public func or(_ fallback: Wrapped) -> Wrapped { self ?? fallback }
///
/// // ✅
/// @inlinable
/// public func or(_ fallback: Wrapped) -> Wrapped { self ?? fallback }
/// ```
///
/// Opt-in: app code and feature modules don't need it. Turn it on in a package's `.swift-format`.
///
/// - Lint: a `public` function, initializer, subscript or computed property with a body and
///   without `@inlinable` (or `@inline(__always)`, `@_transparent`, `@_alwaysEmitIntoClient`,
///   `@usableFromInline`). Adding `@inlinable` breaks the build when the body reaches something
///   that isn't `@usableFromInline`, so it's the author's to add. `open` members and `@objc` or
///   `dynamic` ones are left out.
/// - Format: an internal member, in the same type or extension body, that an `@inlinable` body
///   names gets `@usableFromInline` on its own line. On an internal declaration the attribute
///   always compiles; at worst it is unneeded.
@_spi(Rules)
public final class InlinablePublicAPI: SyntaxFormatRule {
	public override class var ruleName: String { "inlinable-public-api" }

	public override class var isOptIn: Bool { true }

	public static let inlinableSummary: String = "Mark the public API `@inlinable`, so the compiler can specialize it across modules."

	public static let usableSummary: String = "Mark the internal member an `@inlinable` body uses `@usableFromInline`."

	public override func visit(_ node: SourceFileSyntax) -> SourceFileSyntax {
		let collector: InlinableCollector = .init(rule: self)
		collector.walk(node)
		guard isRewriting, !collector.marks.isEmpty else { return node }
		return UsableFromInlineMarker(marks: collector.marks).visit(node)
	}
}

extension AttributeListSyntax {
	fileprivate func contains(named names: Set<String>) -> Bool {
		contains { element in
			guard case let .attribute(attribute) = element else { return false }
			return names.contains(attribute.attributeName.trimmedDescription)
		}
	}
}

extension DeclModifierListSyntax {
	fileprivate func has(_ keywords: Set<Keyword>) -> Bool {
		contains { modifier in
			guard modifier.detail == nil, case let .keyword(keyword) = modifier.name.tokenKind else { return false }
			return keywords.contains(keyword)
		}
	}
}

private final class InlinableCollector: SyntaxVisitor {
	let rule: InlinablePublicAPI
	var marks: Set<SyntaxIdentifier> = []

	private static let inlined: Set<String> = ["inlinable", "inline", "_transparent", "_alwaysEmitIntoClient", "usableFromInline"]

	init(rule: InlinablePublicAPI) {
		self.rule = rule
		super.init(viewMode: .sourceAccurate)
	}

	override func visit(_ node: MemberBlockSyntax) -> SyntaxVisitorContinueKind {
		guard node.parent?.is(ProtocolDeclSyntax.self) != true else { return .skipChildren }

		var inlinableBodies: [Syntax] = []
		var internals: [(name: String, decl: DeclSyntax)] = []

		for member in node.members {
			let decl: DeclSyntax = member.decl
			guard let (attributes, modifiers, name, body) = Self.parts(of: decl) else { continue }

			let isPublic: Bool = modifiers.has([.public])
			let isInternal: Bool = !modifiers.has([.public, .open, .private, .fileprivate, .package])
			let excluded: Bool = modifiers.has([.dynamic, .open]) || attributes.contains(named: ["objc"])

			if attributes.contains(named: ["inlinable", "_transparent", "_alwaysEmitIntoClient"]), let body {
				inlinableBodies.append(body)
			} else if isPublic, !excluded, body != nil, !attributes.contains(named: Self.inlined), rule.shouldFormat(decl) {
				rule.diagnose("\(InlinablePublicAPI.inlinableSummary)", on: decl)
			}

			if isInternal, let name, !attributes.contains(named: ["usableFromInline", "inlinable"]) {
				internals.append((name, decl))
			}
		}

		let used: Set<String> = Set(inlinableBodies.flatMap { body in
			body.tokens(viewMode: .sourceAccurate).compactMap { token -> String? in
				if case let .identifier(name) = token.tokenKind { return name }
				return nil
			}
		})

		for (name, decl) in internals where used.contains(name) && rule.shouldFormat(decl) {
			rule.diagnose("\(InlinablePublicAPI.usableSummary)", on: decl)
			marks.insert(decl.id)
		}

		return .visitChildren
	}

	/// A member's attributes, modifiers, name and body, for the declarations the rule reads.
	private static func parts(of decl: DeclSyntax) -> (AttributeListSyntax, DeclModifierListSyntax, String?, Syntax?)? {
		if let function = decl.as(FunctionDeclSyntax.self) {
			return (function.attributes, function.modifiers, function.name.text, function.body.map(Syntax.init))
		}
		if let initializer = decl.as(InitializerDeclSyntax.self) {
			return (initializer.attributes, initializer.modifiers, nil, initializer.body.map(Syntax.init))
		}
		if let subscriptDecl = decl.as(SubscriptDeclSyntax.self) {
			return (subscriptDecl.attributes, subscriptDecl.modifiers, nil, subscriptDecl.accessorBlock.map(Syntax.init))
		}
		if let variable = decl.as(VariableDeclSyntax.self), variable.bindings.count == 1, let binding = variable.bindings.first {
			let name: String? = binding.pattern.as(IdentifierPatternSyntax.self)?.identifier.text
			// A computed property has a body; a stored one is only a name an inlinable body may read.
			let isComputed: Bool = {
				guard let accessors = binding.accessorBlock else { return false }
				if case let .accessors(list) = accessors.accessors {
					return list.contains { ![.keyword(.willSet), .keyword(.didSet)].contains($0.accessorSpecifier.tokenKind) }
				}
				return true
			}()
			return (variable.attributes, variable.modifiers, name, isComputed ? binding.accessorBlock.map(Syntax.init) : nil)
		}
		return nil
	}
}

/// Puts `@usableFromInline` on its own line in front of each marked declaration.
private final class UsableFromInlineMarker: SyntaxRewriter {
	let marks: Set<SyntaxIdentifier>

	init(marks: Set<SyntaxIdentifier>) {
		self.marks = marks
		super.init(viewMode: .sourceAccurate)
	}

	override func visit(_ node: FunctionDeclSyntax) -> DeclSyntax {
		marks.contains(node.id) ? DeclSyntax(mark(node)) : super.visit(node)
	}

	override func visit(_ node: VariableDeclSyntax) -> DeclSyntax {
		marks.contains(node.id) ? DeclSyntax(mark(node)) : super.visit(node)
	}

	private func mark<D: DeclSyntaxProtocol & WithAttributesSyntax>(_ node: D) -> D {
		guard let first = node.firstToken(viewMode: .sourceAccurate) else { return node }
		let leading: Trivia = first.leadingTrivia
		let indentation: String = leading.indentationAfterLastNewline ?? ""

		var result: D = node
		let attribute: AttributeSyntax = .init(
			atSign: .atSignToken(leadingTrivia: leading),
			attributeName: TypeSyntax(IdentifierTypeSyntax(name: .identifier("usableFromInline"))),
			trailingTrivia: .newline + Trivia(indentation: indentation)
		)

		// The first token, now after the attribute, keeps only its line's indentation.
		let rest: D = result.with(\.leadingTrivia, [])
		result = rest
		result.attributes = AttributeListSyntax([.attribute(attribute)] + Array(rest.attributes))
		return result
	}
}
