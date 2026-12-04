//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// The fork's default configuration, end to end: the printer is bypassed, so what no rule owns
// comes out as written, and formatting twice gives what formatting once gave.
//
//===----------------------------------------------------------------------===//

import Foundation
@_spi(Rules) @testable import SwiftFormat
import XCTest

final class CaptureContextPipelineTests: XCTestCase {
	private func format(_ source: String) throws -> String {
		var output: String = ""
		let formatter: SwiftFormatter = .init(configuration: Configuration())
		try formatter.format(source: source, assumingFileURL: nil, selection: .infinite, to: &output)
		return output
	}

	func testDefaultsMatchTheGuidesEditorconfig() {
		let configuration: Configuration = .init()

		XCTAssertEqual(configuration.indentation, .tabs(1))
		XCTAssertEqual(configuration.tabWidth, 2)
		XCTAssertFalse(configuration.usePrettyPrinter)
	}

	func testDefaultsTurnOffUpstreamRulesThatContradictTheGuide() {
		let rules: [String: Bool] = Configuration().rules

		XCTAssertEqual(rules["use-let-in-every-bound-case-variable"], false)
		XCTAssertEqual(rules["no-empty-trailing-closure-parentheses"], false)
		XCTAssertEqual(rules["use-shorthand-type-names"], true)
		XCTAssertEqual(rules["pattern-let"], true)
		XCTAssertEqual(rules["ordered-imports"], true)
		XCTAssertNil(rules["action-domains"])
		XCTAssertEqual(rules["tca-feature-layout"], false)
	}

	/// extension-generic-constraints: "the one place where type sugar doesn't apply".
	func testExtendedTypesKeepTheirLongForm() throws {
		let source: String = """
			extension Array<Int> {}
			extension Optional<Array<String>> {}
			extension Dictionary<String, Int> {}
			internal let values: Array<Int> = []

			"""
		// extension-generic-constraints spells the extended type out with a `where` clause.
		let expected: String = """
			extension Array where Element == Int {}
			extension Optional where Wrapped == [String] {}
			extension Dictionary where Key == String, Value == Int {}
			internal let values: [Int] = []

			"""

		XCTAssertEqual(try format(source), expected)
	}

	/// swift-declarative-configuration closures open with `{ $0` and chain one level in. The
	/// pretty-printer breaks after `{` and indents the chain again; the fork must leave them as
	/// written.
	private let declarativeConfiguration: String = """
		internal final class ContentView {
			internal let redRoundedView = CocoaView() { $0
				.backgroundColor(.red)
				.layer.scope { $0
					.cornerCurve(.continuous)
					.cornerRadius(12)
				}
			}

			internal func configure() {
				let example = Example { $0
					.property("Test")
					.anotherOne.scoped { $0
						.nested(value)
					}
				}

				self.configure { $0
					.backgroundColor(isEnabled ? .systemBackground : .clear)
				}
			}
		}

		"""

	func testDeclarativeConfigurationClosuresAreUnchanged() throws {
		let once: String = try format(declarativeConfiguration)

		XCTAssertEqual(once, declarativeConfiguration)
	}

	func testDeclarativeConfigurationClosuresHaveNoFindings() throws {
		var findings: [Finding] = []
		let linter: SwiftLinter = .init(configuration: Configuration(), findingConsumer: { findings.append($0) })
		try linter.lint(source: declarativeConfiguration, assumingFileURL: URL(fileURLWithPath: "Example.swift"))

		XCTAssertEqual(findings.map(\.message.text), [])
	}

	/// Every rule has a kebab-case name; upstream's type names still work in configuration files.
	func testUpstreamTypeNamesAreAliases() throws {
		XCTAssertEqual(RuleNames.kebab("UseShorthandTypeNames"), "use-shorthand-type-names")
		XCTAssertEqual(RuleNames.kebab("IdentifiersMustBeASCII"), "identifiers-must-be-ascii")
		XCTAssertEqual(RuleNames.canonical("NeverForceUnwrap"), "never-force-unwrap")

		let configuration: Configuration = try .init(data: Data(#"{ "rules": { "NeverForceUnwrap": true } }"#.utf8))
		XCTAssertEqual(configuration.rules["never-force-unwrap"], true)
		XCTAssertNil(configuration.rules["NeverForceUnwrap"])
	}

	func testCodeNoRuleOwnsComesOutByteIdentical() throws {
		// Spaces, odd spacing, blank lines and a long line: the pretty-printer would rewrite all of
		// them. (Trailing whitespace, the final newline and imports belong to their own rules.)
		let source: String = "internal let  answer: Int = 42\n\n\n\n"
		+ "internal func   compute( _ a:Int )->Int{\n"
		+ "    let sum = a+a\n"
		+ "  let message: String = \"a line far longer than any limit the pretty-printer would have wrapped at, kept\"\n"
		+ "  return sum * 2\n"
		+ "}\n"

		XCTAssertEqual(try format(source), source)
	}

	func testRulePrioritiesOrderTheFormatRules() {
		let rules: [FormatRuleEntry] = [
			.init(name: "b", rewrite: { $1 }),
			.init(name: "c", rewrite: { $1 }),
			.init(name: "a", rewrite: { $1 }),
			.init(name: "d", rewrite: { $1 }),
		]

		let names: [String] = FormatPipeline.ordered(rules, priorities: ["c": 1, "d": -1]).map(\.name)
		XCTAssertEqual(names, ["c", "a", "b", "d"])
		XCTAssertEqual(FormatPipeline.ordered(rules, priorities: [:]).map(\.name), ["a", "b", "c", "d"])
	}

	func testRulePrioritiesAreReadFromTheConfigurationFile() throws {
		let configuration: Configuration = try .init(data: Data(#"{ "rulePriorities": { "trailing-operator": 10 } }"#.utf8))
		XCTAssertEqual(configuration.rulePriorities, ["trailing-operator": 10])
		XCTAssertEqual(Configuration().rulePriorities, [:])
	}

	func testCRLFLineEndingsArePreserved() throws {
		// A guard too long for one line: its short exit goes on the `else` line, with CRLF.
		let source: String = "internal func run() {\r\n\tguard let request = pendingRequests.first(where: { $0.id == requestID }) else {\r\n\t\treturn\r\n\t}\r\n\tstart()\r\n}\r\n"
		let expected: String = "internal func run() {\r\n\tguard let request = pendingRequests.first(where: { $0.id == requestID })\r\n\telse { return }\r\n\tstart()\r\n}\r\n"

		XCTAssertEqual(try format(source), expected)
	}

	/// CRLF files get the same layout as LF files: indentation, blank lines and the final newline.
	func testCRLFFilesGetTheSameLayout() throws {
		let source: String = "internal struct Feature {\r\n\t@Dependency(\\.uuid) private var uuid\r\n\tprivate let value: Int\r\n}"
		let expected: String = "internal struct Feature {\r\n\t@Dependency(\\.uuid)\r\n\tprivate var uuid\r\n\r\n\tprivate let value: Int\r\n}\r\n"

		XCTAssertEqual(Array(try format(source).utf8), Array(expected.utf8))
	}

	func testTheFirstRulesTogetherAreIdempotent() throws {
		let source: String = #"""
			import SwiftUI

			internal struct PlayerView: View {
				@State private var isFullScreen: Bool = false
				@Dependency(\.uuid)
				private var uuid
				private let title: String

				internal var body: some View { Text(title) }

				@MainActor @objc internal func refresh(value: Int?, intent: Intent) -> Int? {
					guard let value else {
						return nil
					}
					guard let request = pending[value],
						request.isCancellable else { return .none }
					let opacity: Double = value.isFinite
						? min(max(value, 0), 1)
						: 0
					let total: Int = value +
					value +
					1
					switch intent {
					case .open(let url): return url.count

					case .search(let query, let engine): return engine.url(for: query)
					case .labeled(label, let value): return value
					}
				}
			}

			"""#

		let expected: String = #"""
			import SwiftUI

			internal struct PlayerView: View {
				@SwiftUI.State
				private var isFullScreen: Bool = false

				@Dependency(\.uuid)
				private var uuid

				private let title: String

				internal var body: some View { Text(title) }

				@MainActor
				@objc
				internal func refresh(
					value: Int?,
					intent: Intent
				) -> Int? {
					guard let value else {
						return nil
					}
					guard
						let request = pending[value],
						request.isCancellable
					else { return .none }
					let opacity: Double = value.isFinite
					? min(max(value, 0), 1)
					: 0
					let total: Int = value
					+ value
					+ 1
					switch intent {
					case let .open(url):
						return url.count

					case let .search(query, engine):
						return engine.url(for: query)

					case .labeled(label, let value):
						return value
					}
				}
			}

			"""#

		let once: String = try format(source)
		XCTAssertEqual(once, expected)
		XCTAssertEqual(try format(once), once)
	}
}
