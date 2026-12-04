//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// An API exposed through an SPI takes a `_` or `__` prefix, and the SPI's name says who it's for:
/// `Internals` by default, `Private` for unstable workarounds our own libraries reach, or a purpose
/// such as `Testing`. One declaration may sit behind several.
///
/// Guide: spi-internals (swift-style fundamentals › Naming).
///
/// ```swift
/// // ⚠️
/// @_spi(Internals) public func updateWithoutObservation() {}
/// @_spi(Extra) public func _update() {}
///
/// // ✅
/// @_spi(Internals) public func _update() {}
/// @_spi(Private) public func _forceLayoutPass() {}
/// @_spi(Internals) @_spi(Testing) public var _pendingActions: [Action]
/// ```
///
/// Whether a purpose name fits is the author's call; only names that say nothing about the
/// audience, such as `Extra`, `Misc` or `Helpers`, are reported. `Internal` is reported as a
/// misspelling of `Internals`.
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

	/// SPI names that say nothing about who the API is for.
	internal static let vagueGroups: Set<String> = [
		"Extra", "Extras", "Misc", "Other", "Others", "Custom", "Hidden", "Helpers", "Utils",
		"Utilities", "Stuff", "Common", "General", "Internal", "SPI", "Spi",
	]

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

		if !name.text.hasPrefix("_") {
			diagnose("Prefix `\(name.text)` with `_`: it is exposed through `@_spi(\(groups[0]))`.", on: name)
		}
		for group in groups where Self.vagueGroups.contains(group) {
			let suggestion: String = group == "Internal" ? "`Internals`" : "`Internals`, `Private` or a purpose such as `Testing`"
			diagnose("Name the SPI of `\(name.text)` after who it's for: \(suggestion), not `\(group)`.", on: name)
		}
		return .visitChildren
	}
}
