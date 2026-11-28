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
/// with underscores or a wrong first letter is `always-use-lower-camel-case`'s. Leading `_`/`__`
/// (spi-internals), a trailing `_` keyword escape and raw identifiers are left as written.
/// Plural acronyms (`userIDs`, `openURLs`) and Apple's mixed-case names (`iOS`, `macOS`, `tvOS`,
/// `watchOS`, `visionOS`, `iPadOS`) are accepted. A wrong first letter (`UserName`, `URLString`
/// for a property) is left to `always-use-lower-camel-case`.
///
/// Lint: Reports the name. It isn't renamed, as a rename can break the build.
@_spi(Rules)
public final class AcronymCase: SyntaxLintRule {
	public override class var ruleName: String { "acronym-case" }

	public override func visit(_ node: IdentifierPatternSyntax) -> SyntaxVisitorContinueKind {
		check(node.identifier, asType: false)
		return .visitChildren
	}

	public override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
		check(node.name, asType: false)
		return .visitChildren
	}

	public override func visit(_ node: FunctionParameterSyntax) -> SyntaxVisitorContinueKind {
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

	private func check(
		_ token: TokenSyntax,
		asType: Bool
	) {
		guard
			case let .identifier(text) = token.tokenKind,
			let suggestion = AcronymSpelling.suggestion(for: text, asType: asType)
		else { return }

		diagnose("Rename `\(text)` to `\(suggestion)`: an acronym keeps one case.", on: token)
	}
}

/// How names should spell their acronyms, by swift-casification.
internal enum AcronymSpelling {
	/// Apple's names whose case is mixed by design, as they start a name and as they continue one.
	internal static let brands: [String] = [
		"visionOS", "watchOS", "iPadOS", "macOS", "tvOS", "iOS",
		"VisionOS", "WatchOS", "MacOS", "TVOS",
	]

	/// The configuration the fork reads names with, set up once: the library's acronyms plus
	/// `HTTP`, `HTTPS` and `HTML` and without `VOID`, and numbers joined to the word before them
	/// (`html5Parser`, `ipv6Host`).
	private static let configured: Void = {
		String.Casification.prepareConfiguration {
			$0.common.acronyms.formUnion(["http", "Http", "HTTP", "https", "Https", "HTTPS", "html", "Html", "HTML"])
			// `Void` is a Swift type name, not the C macro.
			$0.common.acronyms.subtract(["void", "Void", "VOID"])
			$0.camelCase.numbers.separator = ""
			$0.camelCase.numbers.nextTokenMode = .override(.pascal)
		}
	}()

	/// The name with its acronyms in one case, or nil when it already has them so, or differs in
	/// more than case.
	internal static func suggestion(
		for name: String,
		asType: Bool
	) -> String? {
		_ = configured

		// Raw identifiers (`` `test name` ``) and escapes are the author's spelling.
		guard name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }) else { return nil }

		let prefix: Substring = name.prefix { $0 == "_" }
		let body: Substring = name.dropFirst(prefix.count)
		let core: Substring = body.hasSuffix("_") ? body.dropLast() : body
		guard !core.isEmpty, !core.contains("_") else { return nil }

		let expected: String = spelled(String(core), asType: asType)
		guard expected != String(core) else { return nil }

		let actual: [Character] = Array(core)
		let wanted: [Character] = Array(expected)
		guard actual.count == wanted.count, String(core).lowercased() == expected.lowercased() else { return nil }

		// A wrong first letter is always-use-lower-camel-case's (or the type rule's) to report.
		guard actual[0] == wanted[0] else { return nil }

		// Only acronyms written partly lowercase are reported (`Id`, `Url`, `Json`): letters the
		// library would raise, inside an uppercase run of two or more letters in its spelling.
		// Uppercase runs it would lower (`CSS`, `PDF`, `ICloud`, `NeedATab`) are acronyms or words
		// it doesn't know, already in one case. A plural acronym's `s` (`IDs`) is never raised.
		let raised: [Int] = actual.indices.filter { index in
			guard actual[index].isLowercase, wanted[index].isUppercase else { return false }
			let isPlural: Bool = actual[index] == "s" && index > 1 && actual[index - 1].isUppercase && actual[index - 2].isUppercase
			return !isPlural && isInUppercaseRun(index, of: wanted)
		}

		// A raise followed by a lowercase letter would split a word: `HTTPSites` is `HTTP` and
		// `Sites`, not `HTTPS` and `ites`.
		let kept: [Int] = raised.filter { index in
			var end: Int = index
			while raised.contains(end + 1) { end += 1 }
			return !(end + 1 < actual.count && actual[end + 1].isLowercase)
		}

		guard !kept.isEmpty else { return nil }

		var suggestion: [Character] = actual
		for index in kept { suggestion[index] = wanted[index] }
		return String(prefix) + String(suggestion) + (body.hasSuffix("_") ? "_" : "")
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

	/// The name as swift-casification spells it, with Apple's mixed-case names kept: the parts
	/// between them are read on their own.
	private static func spelled(
		_ name: String,
		asType: Bool
	) -> String {
		let characters: [Character] = Array(name)
		let brandRanges: [Range<Int>] = brands
			.flatMap { ranges(of: $0, in: characters) }
			.sorted { $0.lowerBound < $1.lowerBound }

		var result: String = ""
		var position: Int = 0

		func spell(_ part: ArraySlice<Character>) {
			guard !part.isEmpty else { return }
			let isFirst: Bool = result.isEmpty
			result += String(part).case(isFirst && !asType ? .camel : .pascal)
		}

		for range in brandRanges where range.lowerBound >= position {
			spell(characters[position..<range.lowerBound])
			result += String(characters[range])
			position = range.upperBound
		}

		spell(characters[position...])
		return result
	}

	private static func ranges(
		of word: String,
		in characters: [Character]
	) -> [Range<Int>] {
		let pattern: [Character] = Array(word)
		guard pattern.count <= characters.count else { return [] }

		return (0...(characters.count - pattern.count)).compactMap { start in
			Array(characters[start..<(start + pattern.count)]) == pattern ? start..<(start + pattern.count) : nil
		}
	}
}
