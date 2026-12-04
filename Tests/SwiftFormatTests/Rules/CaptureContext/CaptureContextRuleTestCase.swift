//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// Test support for the CaptureContext rules: the StyleChecker tests' `lines(_:in:)` and
// `ruleIDs(in:)` on top of `SwiftLinter`, and a format assertion that also checks idempotence.
//
//===----------------------------------------------------------------------===//

import Foundation
@_spi(Rules) @_spi(Testing) import SwiftFormat
import SwiftOperators
import SwiftParser
import SwiftSyntax
import XCTest
@_spi(Testing) import _SwiftFormatTestSupport

class CaptureContextRuleTestCase: LintOrFormatRuleTestCase {
	/// Every CaptureContext rule, architecture rules included: the set the StyleChecker ran.
	static var captureContextRuleNames: Set<String> {
		Configuration.captureContextRuleNames
	}

	/// The fork's defaults with only `rules` enabled.
	static func configuration(enabling rules: Set<String>) -> Configuration {
		var configuration: Configuration = .init()
		configuration.rules = configuration.rules.mapValues { _ in false }
		for rule in rules { configuration.rules[rule] = true }
		return configuration
	}

	/// The findings of `rules` in `source`, linted the way `swift-format lint` does with the fork's
	/// defaults.
	final func findings(
		in source: String,
		enabling rules: Set<String>,
		adjusting adjust: (inout Configuration) -> Void = { _ in }
	) -> [Finding] {
		let tree: SourceFileSyntax = Parser.parse(source: source)
		let folded: SourceFileSyntax = OperatorTable.standardOperators
			.foldAll(tree) { _ in }
			.as(SourceFileSyntax.self)!

		var findings: [Finding] = []
		var configuration: Configuration = Self.configuration(enabling: rules)
		adjust(&configuration)
		let linter: SwiftLinter = .init(
			configuration: configuration,
			findingConsumer: { findings.append($0) }
		)

		try! linter.lint(
			syntax: folded,
			source: source,
			operatorTable: .standardOperators,
			assumingFileURL: URL(fileURLWithPath: "Example.swift")
		)

		return findings.sorted { lhs, rhs in
			let left: (Int, Int) = (lhs.location?.line ?? 0, lhs.location?.column ?? 0)
			let right: (Int, Int) = (rhs.location?.line ?? 0, rhs.location?.column ?? 0)
			return left < right
		}
	}

	/// The lines where `rule` reports in `source`.
	final func lines(
		_ rule: any Rule.Type,
		in source: String
	) -> [Int] {
		findings(in: source, enabling: [rule.ruleName]).compactMap(\.location?.line)
	}

	/// The rules the arx-browser StyleChecker had: every CaptureContext rule but the ones added in
	/// the fork (the whitespace rules and the measured guard rules).
	static var styleCheckerRuleNames: Set<String> {
		let forkAdded: [String] = [
			TrailingWhitespace.ruleName,
			FinalNewline.ruleName,
			GuardTwoLine.ruleName,
			GuardComplexElseBlock.ruleName,
			ArgumentLayout.ruleName,
			FunctionDeclarations.ruleName,
			NestedCallHugging.ruleName,
			SwitchCaseLayout.ruleName,
			OperatorLayout.ruleName,
			ClosureLayout.ruleName,
			AcronymCase.ruleName,
			ExplicitAccessControl.ruleName,
			ModifierOrder.ruleName,
			ClosureAttributeOrder.ruleName,
			ExtensionGenericConstraints.ruleName,
			TypeOnTheLeft.ruleName,
			ErrorReporting.ruleName,
			ResponsibilityNames.ruleName,
			SPIInternals.ruleName,
			SwitchTrue.ruleName,
			WeakCaptures.ruleName,
			GenericDeclarations.ruleName,
			TrailingClosures.ruleName,
			ClosureTypes.ruleName,
			StructInitializers.ruleName,
			TypeLayout.ruleName,
			FunctionReferences.ruleName,
			ExplicitSelf.ruleName,
			InlinablePublicAPI.ruleName,
			TCAFeatureLayout.ruleName,
		]
		return captureContextRuleNames.subtracting(forkAdded)
	}

	/// Every StyleChecker rule that reports in `source`, by name.
	final func ruleIDs(in source: String) -> Set<String> {
		Set(findings(in: source, enabling: Self.styleCheckerRuleNames).map(\.category.description))
	}

	/// `source` formatted the way `swift-format format` does with the fork's defaults and only
	/// `rules` enabled, run in the order `priorities` gives.
	final func formatted(
		_ source: String,
		enabling rules: Set<String>,
		priorities: [String: Int] = [:],
		adjusting adjust: (inout Configuration) -> Void = { _ in }
	) -> String {
		var output: String = ""
		var configuration: Configuration = Self.configuration(enabling: rules)
		configuration.rulePriorities = priorities
		adjust(&configuration)
		let formatter: SwiftFormatter = .init(configuration: configuration)
		try! formatter.format(source: source, assumingFileURL: nil, selection: .infinite, to: &output)
		return output
	}

	/// Asserts that `rule` formats `input` as `expected` with the fork's indentation, reporting
	/// `findings`, and that formatting `expected` again changes nothing and reports nothing.
	final func assertStyleFormatting(
		_ rule: SyntaxFormatRule.Type,
		input: String,
		expected: String,
		findings: [FindingSpec],
		file: StaticString = #filePath,
		line: UInt = #line
	) {
		var configuration: Configuration = .forTesting(enabledRule: rule.ruleName)
		configuration.indentation = .tabs(1)
		configuration.tabWidth = 2

		assertFormatting(
			rule,
			input: input,
			expected: expected,
			findings: findings,
			configuration: configuration,
			file: file,
			line: line
		)

		assertFormatting(
			rule,
			input: expected,
			expected: expected,
			findings: [],
			configuration: configuration,
			file: file,
			line: line
		)
	}

	/// Asserts that `rule` leaves already-correct `source` unchanged and reports nothing.
	final func assertStyleUnchanged(
		_ rule: SyntaxFormatRule.Type,
		_ source: String,
		file: StaticString = #filePath,
		line: UInt = #line
	) {
		assertStyleFormatting(rule, input: source, expected: source, findings: [], file: file, line: line)
	}
}
