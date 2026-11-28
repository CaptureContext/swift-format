//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
//===----------------------------------------------------------------------===//

import SwiftParser
import SwiftSyntax

/// Extend `Array`, `Optional` or `Dictionary` with a `where` clause, not `extension [Int]`,
/// `extension Int?` or `extension Array<Int>`.
///
/// Guide: extension-generic-constraints (swift-style declarations › Extensions).
///
/// ```swift
/// // ❌
/// extension [Tab] {}
/// extension String? {}
/// extension [Space.ID: [Tab]] {}
/// extension Array<Tab> {}
///
/// // ✅
/// extension Array where Element == Tab {}
/// extension Optional where Wrapped == String {}
/// extension Dictionary where Key == Space.ID, Value == [Tab] {}
/// extension Array where Element == Tab {}
/// ```
///
/// Format: Spells the extended type out and puts its arguments first in the `where` clause. Both
/// forms declare the same extension.
@_spi(Rules)
public final class ExtensionGenericConstraints: SyntaxFormatRule {
	public override class var ruleName: String { "extension-generic-constraints" }

	public static let summary: String = "Extend the generic type with a `where` clause: `extension Array where Element == Tab`."

	public override func visit(_ node: ExtensionDeclSyntax) -> DeclSyntax {
		guard
			let (name, requirements) = Self.spelledOut(node.extendedType),
			!node.extendedType.trimmedDescription.contains(where: \.isNewline)
		else { return DeclSyntax(node) }

		diagnose("\(Self.summary)", on: node.extendedType)

		let existing: String = node.genericWhereClause?.requirements.trimmedDescription ?? ""
		let clauseText: String = (requirements + (existing.isEmpty ? [] : [existing])).joined(separator: ", ")
		let parsed: SourceFileSyntax = Parser.parse(source: "extension \(name) where \(clauseText) {}")

		guard
			let parsedDecl = parsed.statements.first?.item.as(ExtensionDeclSyntax.self),
			var clause = parsedDecl.genericWhereClause,
			!parsedDecl.hasError
		else { return DeclSyntax(node) }

		let typeTrailing: Trivia = node.extendedType.trailingTrivia
		var result: ExtensionDeclSyntax = node
		result.extendedType = TypeSyntax(
			IdentifierTypeSyntax(name: .identifier(name))
				.with(\.leadingTrivia, node.extendedType.leadingTrivia)
				.with(\.trailingTrivia, typeTrailing)
		)

		clause.leadingTrivia = []
		clause.trailingTrivia = node.genericWhereClause?.trailingTrivia ?? .space
		result.genericWhereClause = clause
		return DeclSyntax(result)
	}

	/// The generic type's name and its arguments as same-type requirements, for a sugared or
	/// specialized `Array`, `Optional` or `Dictionary`.
	private static func spelledOut(_ type: TypeSyntax) -> (String, [String])? {
		if let array = type.as(ArrayTypeSyntax.self) {
			return ("Array", ["Element == \(array.element.trimmedDescription)"])
		}
		if let optional = type.as(OptionalTypeSyntax.self) {
			return ("Optional", ["Wrapped == \(optional.wrappedType.trimmedDescription)"])
		}
		if let dictionary = type.as(DictionaryTypeSyntax.self) {
			return ("Dictionary", ["Key == \(dictionary.key.trimmedDescription)", "Value == \(dictionary.value.trimmedDescription)"])
		}

		guard
			let identifier = type.as(IdentifierTypeSyntax.self),
			let arguments = identifier.genericArgumentClause?.arguments
		else { return nil }

		let values: [String] = arguments.map(\.argument.trimmedDescription)
		switch (identifier.name.text, values.count) {
		case ("Array", 1): return ("Array", ["Element == \(values[0])"])
		case ("Optional", 1): return ("Optional", ["Wrapped == \(values[0])"])
		case ("Dictionary", 2): return ("Dictionary", ["Key == \(values[0])", "Value == \(values[1])"])
		default: return nil
		}
	}
}
