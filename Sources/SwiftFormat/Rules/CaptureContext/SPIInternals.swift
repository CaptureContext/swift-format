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
/// A mirror is reported too: a function that isn't public, next to a public or underscored one in
/// the same body, with the same parameter labels and types and that one's name plus a capitalized
/// suffix (`sendWithoutAnimation` next to `send`, `_sendImmediately` next to `_send`). It takes
/// one more `_` than what it mirrors: `_send`, `__send`.
///
/// Lint: Reports the declaration; a rename is the author's.
@_spi(Rules)
public final class SPIInternals: SyntaxLintRule {
	public override class var ruleName: String { "spi-internals" }

	public override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind { check(node.attributes, node.name) }

	public static func mirrorSummary(of original: String) -> String {
		"Name a mirror of `\(original)` `_\(original)`, one underscore further in, not like a new API."
	}

	public override func visit(_ node: MemberBlockSyntax) -> SyntaxVisitorContinueKind {
		let functions: [FunctionDeclSyntax] = node.members.compactMap { $0.decl.as(FunctionDeclSyntax.self) }

		func parameters(_ function: FunctionDeclSyntax) -> [String] {
			function.signature.parameterClause.parameters.map { "\($0.firstName.text):\($0.type.trimmedDescription)" }
		}

		func isExposed(_ function: FunctionDeclSyntax) -> Bool {
			function.name.text.hasPrefix("_")
				|| function.modifiers.contains { [.keyword(.public), .keyword(.open)].contains($0.name.tokenKind) }
		}

		for function in functions where !function.modifiers.contains(where: { [.keyword(.public), .keyword(.open)].contains($0.name.tokenKind) }) {
			let name: String = function.name.text
			guard let original = functions.first(where: { candidate in
				candidate.id != function.id
					&& isExposed(candidate)
					&& name.count > candidate.name.text.count
					&& name.hasPrefix(candidate.name.text)
					&& name.dropFirst(candidate.name.text.count).first?.isUppercase == true
					&& parameters(candidate) == parameters(function)
			}) else { continue }

			diagnose("\(Self.mirrorSummary(of: original.name.text))", on: function.name)
		}

		return .visitChildren
	}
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
