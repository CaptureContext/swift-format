//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// An API exposed through `@_spi(Internals)` takes a `_` or `__` prefix, and an underscored SPI is
/// exposed through `@_spi(Internals)`.
///
/// Guide: spi-internals (swift-style fundamentals › Naming).
///
/// ```swift
/// // ⚠️
/// @_spi(Internals) public func reduceWithoutObservation() {}
/// @_spi(Private) public func _reduce() {}
///
/// // ✅
/// @_spi(Internals) public func _reduce() {}
/// ```
///
/// An internal mirror of a public API (`sendWithoutAnimation` next to `send`) can't be told from a
/// new API by its syntax, and isn't checked.
///
/// Lint: Reports the declaration; a rename is the author's.
@_spi(Rules)
public final class SPIInternals: SyntaxLintRule {
	public override class var ruleName: String { "spi-internals" }

	public override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind { check(node.attributes, node.name) }
	public override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind { check(node.attributes, node.name) }
	public override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind { check(node.attributes, node.name) }
	public override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind { check(node.attributes, node.name) }
	public override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind { check(node.attributes, node.name) }
	public override func visit(_ node: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind { check(node.attributes, node.name) }
	public override func visit(_ node: TypeAliasDeclSyntax) -> SyntaxVisitorContinueKind { check(node.attributes, node.name) }

	public override func visit(_ node: VariableDeclSyntax) -> SyntaxVisitorContinueKind {
		guard let name = node.bindings.first?.pattern.as(IdentifierPatternSyntax.self)?.identifier else { return .visitChildren }
		return check(node.attributes, name)
	}

	private func check(
		_ attributes: AttributeListSyntax,
		_ name: TokenSyntax
	) -> SyntaxVisitorContinueKind {
		let groups: [String] = attributes.compactMap { element in
			guard
				case .attribute(let attribute) = element,
				attribute.attributeName.trimmedDescription == "_spi"
			else { return nil }
			return attribute.arguments?.trimmedDescription
		}
		guard !groups.isEmpty else { return .visitChildren }

		let isUnderscored: Bool = name.text.hasPrefix("_")
		if groups.contains("Internals"), !isUnderscored {
			diagnose("Prefix `\(name.text)` with `_`: it is exposed through `@_spi(Internals)`.", on: name)
		} else if !groups.contains("Internals"), isUnderscored {
			diagnose("Expose `\(name.text)` through `@_spi(Internals)`.", on: name)
		}
		return .visitChildren
	}
}
