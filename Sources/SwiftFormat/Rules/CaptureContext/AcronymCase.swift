//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
//===----------------------------------------------------------------------===//

import Casification
import SwiftSyntax

/// Keep every letter of an acronym in one case: `userID`, `isURLValid`, `urlString`, `JSONDecoder`.
///
/// Guide: naming (swift-style fundamentals › Naming): "Keep every letter of an acronym in the same
/// case (url/URL, id/ID)."
///
/// A declared name is compared with its camel case (Pascal case for types) as swift-casification
/// spells it, and only acronyms written partly lowercase are reported: letters the library would
/// raise inside an uppercase run (`userId` → `userID`). Uppercase runs it would lower are acronyms
/// or words it doesn't know (`importCSV`, `syncsWithICloud`), already in one case, and stay. A name
/// with underscores or a wrong first letter is `prefer-lower-camel-case`'s. Leading `_`/`__`
/// (spi-internals), a trailing `_` keyword escape and raw identifiers are left as written.
/// Plural acronyms (`userIDs`, `openURLs`) are accepted. Brands (`iOS`, `macOS`, configured in
/// `naming.brands`) are accepted as written, with the first letter raised (`MacOS`) or in capitals
/// (`isIOS`), and all lowercase at a name's start (`iosVersion`); another mix (`isIos`) is
/// reported. The acronyms come from `naming.acronyms`. A wrong first letter (`UserName`, `URLString`
/// for a property) is left to `prefer-lower-camel-case`.
///
/// Lint: Reports the name. It isn't renamed, as a rename can break the build.
@_spi(Rules)
public final class AcronymCase: SyntaxLintRule {
	public override class var ruleName: String { "acronym-case" }

	public override func visit(_ node: IdentifierPatternSyntax) -> SyntaxVisitorContinueKind {
		// `if let name {` unwraps a name declared elsewhere, and an override's name is its
		// superclass's: neither is declared here.
		let isShorthandUnwrap: Bool = node.parent?.as(OptionalBindingConditionSyntax.self)?.initializer == nil
		&& node.parent?.is(OptionalBindingConditionSyntax.self) == true
		let overridden: Bool = Self.isOverride(node)
		guard !isShorthandUnwrap, !overridden else { return .visitChildren }

		check(node.identifier, asType: false)
		return .visitChildren
	}

	public override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
		guard !node.modifiers.contains(where: { $0.name.tokenKind == .keyword(.override) }) else { return .visitChildren }
		check(node.name, asType: false)
		return .visitChildren
	}

	public override func visit(_ node: FunctionParameterSyntax) -> SyntaxVisitorContinueKind {
		guard !Self.isOverride(node) else { return .visitChildren }
		check(node.firstName, asType: false)
		if let secondName = node.secondName { check(secondName, asType: false) }
		return .visitChildren
	}

	public override func visit(_ node: EnumCaseElementSyntax) -> SyntaxVisitorContinueKind {
		check(node.name, asType: false)
		return .visitChildren
	}

	public override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
		check(node.name, asType: true)
		return .visitChildren
	}

	public override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind {
		check(node.name, asType: true)
		return .visitChildren
	}

	public override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind {
		check(node.name, asType: true)
		return .visitChildren
	}

	public override func visit(_ node: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind {
		check(node.name, asType: true)
		return .visitChildren
	}

	public override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind {
		check(node.name, asType: true)
		return .visitChildren
	}

	public override func visit(_ node: TypeAliasDeclSyntax) -> SyntaxVisitorContinueKind {
		check(node.name, asType: true)
		return .visitChildren
	}

	/// Whether the node belongs to a declaration marked `override`.
	private static func isOverride(_ node: some SyntaxProtocol) -> Bool {
		var ancestor: Syntax? = node.parent
		while let current = ancestor {
			if let decl = current.asProtocol(WithModifiersSyntax.self), current.is(DeclSyntax.self) {
				return decl.modifiers.contains { $0.name.tokenKind == .keyword(.override) }
			}
			ancestor = current.parent
		}
		return false
	}

	private lazy var spelling: AcronymSpelling = .init(context.configuration.naming)

	private func check(
		_ token: TokenSyntax,
		asType: Bool
	) {
		guard
			case let .identifier(text) = token.tokenKind,
			let suggestion = spelling.respelling(of: text, asType: asType)
		else { return }

		let reason: String = suggestion.fixesBrand ? "a brand is written as configured, or in capitals" : "an acronym keeps one case"
		diagnose("Rename `\(text)` to `\(suggestion.name)`: \(reason).", on: token)
	}
}

/// How names should spell their acronyms and brands, by swift-casification and the configured
/// `naming` lists.
internal struct AcronymSpelling {
	/// Every spelling of the configured acronyms swift-casification matches: `url`, `Url`, `URL`.
	private let acronyms: Set<Substring>

	/// The configured brands as written, longest first: `visionOS`, `iCloud`, `iOS`.
	private let brands: [String]

	internal init(_ naming: NamingConfiguration) {
		var acronyms: Set<Substring> = []
		var brands: [String] = naming.brands

		for entry in naming.acronyms where !entry.isEmpty {
			guard entry == entry.uppercased() else {
				// `iCloud` in the acronym list: swift-casification would write it `ICLOUD`.
				brands.append(entry)
				continue
			}
			let lower: String = entry.lowercased()
			acronyms.formUnion([Substring(entry), Substring(lower), Substring(lower.prefix(1).uppercased() + lower.dropFirst())])
		}

		self.acronyms = acronyms
		self.brands = Array(Set(brands.filter { !$0.isEmpty })).sorted { ($0.count, $0) > ($1.count, $1) }
	}

	/// The name with its acronyms in one case and its brands spelled as configured, or nil when it
	/// already has them so, or differs in more than case.
	internal func suggestion(
		for name: String,
		asType: Bool
	) -> String? {
		respelling(of: name, asType: asType)?.name
	}

	/// The suggestion, and whether it respells a brand.
	internal func respelling(
		of name: String,
		asType: Bool
	) -> (name: String, fixesBrand: Bool)? {
		// Raw identifiers (`` `test name` ``) and escapes are the author's spelling.
		guard name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }) else { return nil }

		let prefix: Substring = name.prefix { $0 == "_" }
		let body: Substring = name.dropFirst(prefix.count)
		let core: Substring = body.hasSuffix("_") ? body.dropLast() : body
		guard !core.isEmpty, !core.contains("_") else { return nil }

		let actual: [Character] = Array(core)
		let (wanted, brandFixes): ([Character], Set<Int>) = spelled(actual, asType: asType)
		guard wanted != actual else { return nil }
		guard actual.count == wanted.count, String(core).lowercased() == String(wanted).lowercased() else { return nil }

		// A wrong first letter is prefer-lower-camel-case's (or the type rule's) to report.
		guard actual[0] == wanted[0] else { return nil }

		// Only acronyms written partly lowercase are reported (`Id`, `Url`, `Json`): letters the
		// library would raise, inside an uppercase run of two or more letters in its spelling.
		// Uppercase runs it would lower (`CSS`, `PDF`, `NeedATab`) are acronyms or words it doesn't
		// know, already in one case. A plural acronym's `s` (`IDs`) is never raised.
		let raised: [Int] = actual.indices.filter { index in
			guard !brandFixes.contains(index), actual[index].isLowercase, wanted[index].isUppercase else { return false }
			let isPlural: Bool = actual[index] == "s" && index > 1 && actual[index - 1].isUppercase && actual[index - 2].isUppercase
			return !isPlural && Self.isInUppercaseRun(index, of: wanted)
		}

		// A raise followed by a lowercase letter would split a word: `HTTPSites` is `HTTP` and
		// `Sites`, not `HTTPS` and `ites`.
		let kept: [Int] = raised.filter { index in
			var end: Int = index
			while raised.contains(end + 1) { end += 1 }
			return !(end + 1 < actual.count && actual[end + 1].isLowercase)
		} + brandFixes.sorted()

		guard !kept.isEmpty else { return nil }

		var suggestion: [Character] = actual
		for index in kept { suggestion[index] = wanted[index] }
		return (String(prefix) + String(suggestion) + (body.hasSuffix("_") ? "_" : ""), !brandFixes.isEmpty)
	}

	/// Whether the character at `index` is part of two or more uppercase letters in a row.
	private static func isInUppercaseRun(
		_ index: Int,
		of characters: [Character]
	) -> Bool {
		let before: Bool = index > 0 && characters[index - 1].isUppercase
		let after: Bool = index + 1 < characters.count && characters[index + 1].isUppercase
		return characters[index].isUppercase && (before || after)
	}

	/// The name as swift-casification spells it with the configured acronyms, brands spelled as
	/// configured, and the positions where a brand was written in another mix of cases.
	private func spelled(
		_ characters: [Character],
		asType: Bool
	) -> ([Character], Set<Int>) {
		var result: [Character] = []
		var brandFixes: Set<Int> = []
		var position: Int = 0

		func spell(_ part: ArraySlice<Character>) {
			guard !part.isEmpty else { return }
			let isFirst: Bool = result.isEmpty
			let text: String = withCasification({
				$0.common.acronyms = acronyms
				$0.camelCase.numbers.separator = ""
				$0.camelCase.numbers.nextTokenMode = .override(.pascal)
			}) {
				String(part).case(isFirst && !asType ? .camel : .pascal)
			}
			result += Array(text)
		}

		for occurrence in brandOccurrences(in: characters, asType: asType) where occurrence.range.lowerBound >= position {
			spell(characters[position..<occurrence.range.lowerBound])
			let written: ArraySlice<Character> = characters[occurrence.range]
			for (offset, character) in occurrence.spelling.enumerated() where written[occurrence.range.lowerBound + offset] != character {
				brandFixes.insert(occurrence.range.lowerBound + offset)
			}
			result += occurrence.spelling
			position = occurrence.range.upperBound
		}

		spell(characters[position...])
		return (result, brandFixes)
	}

	/// The brands in a name, matched without case where a word starts and ends, with the spelling
	/// each should have: as written when that is accepted, otherwise the brand with its first
	/// letter raised (`isIos` → `IOS`, `syncsWithIcloud` → `ICloud`), or as configured at the start.
	private func brandOccurrences(
		in characters: [Character],
		asType: Bool
	) -> [(range: Range<Int>, spelling: [Character])] {
		var found: [(range: Range<Int>, spelling: [Character])] = []
		var taken: Set<Int> = []
		let lowered: [Character] = characters.map { Character($0.lowercased()) }

		for brand in brands {
			let pattern: [Character] = Array(brand.lowercased())
			guard pattern.count <= characters.count else { continue }

			let raisedFirst: String = brand.prefix(1).uppercased() + brand.dropFirst()
			var accepted: Set<String> = [brand, raisedFirst, brand.uppercased()]
			let atStart: [Character]

			if asType {
				atStart = Array(raisedFirst)
			} else {
				accepted.insert(brand.lowercased())
				atStart = Array(brand)
			}

			for start in 0...(characters.count - pattern.count) {
				let end: Int = start + pattern.count
				guard
					Array(lowered[start..<end]) == pattern,
					!(start..<end).contains(where: taken.contains),
					start == 0 || characters[start].isUppercase,
					end == characters.count || !characters[end].isLowercase
				else { continue }

				let written: String = String(characters[start..<end])
				let spelling: [Character] = accepted.contains(written) ? Array(written) : (start == 0 ? atStart : Array(raisedFirst))

				found.append((start..<end, spelling))
				taken.formUnion(start..<end)
			}
		}

		return found.sorted { $0.range.lowerBound < $1.range.lowerBound }
	}
}
