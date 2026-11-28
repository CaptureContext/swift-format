//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// Which upstream rules the fork runs by default, and why. Each decision names the CaptureContext
// swift-style guide rule (content/style-guide/swift/<id>.md) it maps to. The CaptureContext rules
// themselves are in Rules/CaptureContext and are enabled by the generated registry, except the
// project-specific architecture rules, which are opt-in.
//
// Upstream's own defaults stay available as `Configuration.defaultRuleEnablements`.
//
//===----------------------------------------------------------------------===//

extension Configuration {
	/// The upstream rules whose default the fork changes, with the reason for each.
	///
	/// - `true`: the rule states what the guide states.
	/// - `false`: the rule contradicts the guide, or the guide doesn't state it (left for the user to
	///   turn on), or its rewrite relies on the pretty-printer to lay out what it produces.
	public static let captureContextUpstreamRuleDecisions: [String: (enabled: Bool, reason: String)] = [
		// Kept: the rule states what the guide states.
		"AlwaysUseLowerCamelCase": (true, "naming: camelCase for everything but types; lint only, a rename may break the build"),
		"TypeNamesShouldBeCapitalized": (true, "naming: PascalCase types; lint only, a rename may break the build"),
		"UseShorthandTypeNames": (true, "type-sugar: Value?, [Value], [Key: Value]; patched to leave extended types alone (extension-generic-constraints)"),
		"UseSingleLinePropertyGetter": (true, "read-only-properties: omit `get`"),
		"NoBlockComments": (true, "comments: use // and ///, never /* */"),
		"UseTripleSlashForDocumentationComments": (true, "comments: use ///, never /** */"),
		"OrderedImports": (true, "chosen by the user: sorted imports, `@testable` ones in a group of their own"),

		// Dropped: the rule contradicts the guide.
		"UseLetInEveryBoundCaseVariable": (false, "contradicts pattern-let: `case let .x(value)`"),
		"NoEmptyLinesOpeningClosingBraces": (false, "contradicts if-chain-separation: a blank line before `} else`"),
		"NoEmptyTrailingClosureParentheses": (false, "contradicts calls-and-operators: `CocoaView() { $0` configuration closures"),
		"UseSynthesizedInitializer": (false, "contradicts struct-initializers: always an explicit initializer"),
		"NoLeadingUnderscores": (false, "contradicts spi-internals: `_` and `__` prefixes"),
		"ValidateDocumentationComments": (false, "contradicts documentation-parameters: asks for `- Parameter` with one parameter"),

		// Dropped: the guide doesn't state it. On upstream by default; left for the user to decide.
		"AmbiguousTrailingClosureOverload": (false, "not in the guide"),
		"AvoidRetroactiveConformances": (false, "not in the guide"),
		"DoNotUseSemicolons": (false, "not in the guide"),
		"DontRepeatTypeInStaticProperties": (false, "not in the guide"),
		"FileScopedDeclarationPrivacy": (false, "not in the guide (explicit-access-control asks for an access level, not which one)"),
		"FullyIndirectEnum": (false, "not in the guide"),
		"GroupNumericLiterals": (false, "not in the guide"),
		"IdentifiersMustBeASCII": (false, "not in the guide"),
		"NoAccessLevelOnExtensionDeclaration": (false, "not in the guide"),
		"NoAssignmentInExpressions": (false, "not in the guide"),
		"NoCasesWithOnlyFallthrough": (false, "not in the guide"),
		"NoLabelsInCasePatterns": (false, "not in the guide"),
		"NoParensAroundConditions": (false, "not in the guide"),
		"NoPlaygroundLiterals": (false, "not in the guide"),
		"NoVoidReturnOnFunctionSignature": (false, "not in the guide"),
		"OneCasePerLine": (false, "not in the guide"),
		"OneVariableDeclarationPerLine": (false, "not in the guide"),
		"OnlyOneTrailingClosureArgument": (false, "not in the guide"),

		"ReplaceForEachWithForLoop": (false, "not in the guide"),
		"ReturnVoidInsteadOfEmptyTuple": (false, "not in the guide"),
		"UseExplicitNilCheckInConditions": (false, "not in the guide"),

		// Off upstream too (opt-in); recorded so the table covers every upstream rule.
		"AllPublicDeclarationsHaveDocumentation": (false, "not in the guide"),
		"AlwaysUseLiteralForEmptyCollectionInit": (false, "close to type-on-the-left, but it also adds types to locals the guide lets infer"),
		"BeginDocumentationCommentWithOneLineSummary": (false, "not in the guide"),
		"NeverForceUnwrap": (false, "not in the guide"),
		"NeverUseForceTry": (false, "not in the guide"),
		"NeverUseImplicitlyUnwrappedOptionals": (false, "not in the guide"),
		"OmitExplicitReturns": (false, "not in the guide"),
		"SwiftTestingNamingConventions": (false, "not in the guide"),
		"UseEarlyExits": (false, "golden-path states it, but the rewrite builds guards the pretty-printer lays out"),
		"UseWhereClausesInForLoops": (false, "not in the guide"),
	]

	/// The names of the fork's own rules, as opposed to upstream's.
	public static var captureContextRuleNames: Set<String> { RuleRegistry.captureContextRules }

	/// The fork's default rule enablements: upstream's registry with the decisions above applied.
	public static var captureContextRuleEnablements: [String: Bool] {
		var rules: [String: Bool] = defaultRuleEnablements

		for (name, decision) in captureContextUpstreamRuleDecisions {
			let canonical: String = RuleNames.canonical(name)
			if rules[canonical] != nil { rules[canonical] = decision.enabled }
		}

		return rules
	}
}

/// The line lengths CaptureContext layout rules weigh shapes against.
///
/// - `local` counts from the first character of the line, without indentation, so a construct has
///   the same shape at any depth.
/// - `global` counts indentation too, with tabs at the configured tab width; nil leaves it out.
///
/// A shape fits when it is within both.
public struct PreferredLineLimit: Codable, Equatable, Sendable {
	public var local: Int
	public var global: Int?

	public init(
		local: Int = 80,
		global: Int? = nil
	) {
		self.local = local
		self.global = global
	}

	public init(from decoder: Decoder) throws {
		let container: KeyedDecodingContainer<CodingKeys> = try decoder.container(keyedBy: CodingKeys.self)
		self.local = try container.decodeIfPresent(Int.self, forKey: .local) ?? 80
		self.global = try container.decodeIfPresent(Int.self, forKey: .global)
	}

	private enum CodingKeys: String, CodingKey {
		case local
		case global
	}
}

/// The acronyms and brands names are read with (`acronym-case`), through swift-casification.
///
/// ```json
/// { "naming": { "acronyms": ["ID", "URL", "…"], "brands": ["iOS", "macOS", "iCloud"] } }
/// ```
///
/// Each list replaces the default when given, so a project can add to it or remove from it.
public struct NamingConfiguration: Codable, Equatable, Sendable {
	/// Acronyms, written in capitals: `URL` also stands for `url` and `Url`. A name keeps every letter
	/// of one in the same case. An entry that isn't all capitals (`iCloud`) is read as a brand.
	public var acronyms: [String]

	/// Names whose case is mixed by design, as written: `iOS`, `macOS`, `iCloud`. Inside a name, a
	/// brand is accepted as written, with its first letter raised (`MacOS`, `ICloud`) or in
	/// capitals (`IOS`), and all lowercase at the start of a camel-case name (`iosVersion`). Any
	/// other mix (`isIos`, `syncsWithIcloud`) is reported.
	public var brands: [String]

	/// The acronyms of swift-casification 0.7.0 without `VOID` (a Swift type name, not the C
	/// macro), plus `HTTP`, `HTTPS` and `HTML`.
	public static let defaultAcronyms: [String] = [
		"HTML", "HTTP", "HTTPS", "ID", "IDFA", "JSON", "NPM", "NS", "SF", "SK", "SPM", "UI", "ULID", "URI",
		"URL", "USID", "UUID", "UX", "XML", "YAML",
	]

	/// Apple's platform names.
	public static let defaultBrands: [String] = ["iOS", "iPadOS", "macOS", "tvOS", "watchOS", "visionOS"]

	public init(
		acronyms: [String] = Self.defaultAcronyms,
		brands: [String] = Self.defaultBrands
	) {
		self.acronyms = acronyms
		self.brands = brands
	}

	public init(from decoder: Decoder) throws {
		let container: KeyedDecodingContainer<CodingKeys> = try decoder.container(keyedBy: CodingKeys.self)
		self.acronyms = try container.decodeIfPresent([String].self, forKey: .acronyms) ?? Self.defaultAcronyms
		self.brands = try container.decodeIfPresent([String].self, forKey: .brands) ?? Self.defaultBrands
	}

	private enum CodingKeys: String, CodingKey {
		case acronyms
		case brands
	}
}

/// Parameters of rules, by rule name and then parameter name. Values are written as JSON numbers,
/// booleans or strings and read as text, the same way `// format:adjust` comments write them.
///
/// ```json
/// { "ruleParameters": { "argument-layout": { "inline-labeled-arguments": 2 } } }
/// ```
///
/// A rule reads only the parameters it documents; others are ignored. Rule names may be the old
/// names `RuleNames.renamed` keeps.
public struct RuleParameters: Codable, Equatable, Sendable {
	/// Values by rule name, then by parameter name.
	public var values: [String: [String: String]]

	public init(_ values: [String: [String: String]] = [:]) {
		var canonical: [String: [String: String]] = [:]
		for (rule, parameters) in values {
			canonical[RuleNames.canonical(rule), default: [:]].merge(parameters) { $1 }
		}
		self.values = canonical
	}

	/// The configured value of a rule's parameter.
	public subscript(rule: String, parameter: String) -> String? {
		values[RuleNames.canonical(rule)]?[parameter]
	}

	public init(from decoder: Decoder) throws {
		let container: [String: [String: Scalar]] = try decoder.singleValueContainer().decode([String: [String: Scalar]].self)
		self.init(container.mapValues { $0.mapValues(\.text) })
	}

	public func encode(to encoder: Encoder) throws {
		var container: SingleValueEncodingContainer = encoder.singleValueContainer()
		try container.encode(values)
	}

	/// A JSON number, boolean or string, kept as its text.
	private struct Scalar: Decodable {
		let text: String

		init(from decoder: Decoder) throws {
			let container: SingleValueDecodingContainer = try decoder.singleValueContainer()
			if let value = try? container.decode(Bool.self) {
				text = String(value)
			} else if let value = try? container.decode(Int.self) {
				text = String(value)
			} else if let value = try? container.decode(Double.self) {
				text = String(value)
			} else {
				text = try container.decode(String.self)
			}
		}
	}
}
