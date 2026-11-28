//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// The fork's default configuration, end to end: the printer is bypassed, so what no rule owns
// comes out as written, and formatting twice gives what formatting once gave.
//
//===----------------------------------------------------------------------===//

import Foundation
@_spi(Rules) import SwiftFormat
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

		XCTAssertEqual(rules["UseLetInEveryBoundCaseVariable"], false)
		XCTAssertEqual(rules["NoEmptyTrailingClosureParentheses"], false)
		XCTAssertEqual(rules["UseShorthandTypeNames"], true)
		XCTAssertEqual(rules["pattern-let"], true)
		XCTAssertEqual(rules["action-domains"], false)
	}

	/// extension-generic-constraints: "the one place where type sugar doesn't apply".
	func testExtendedTypesKeepTheirLongForm() throws {
		let source: String = """
			extension Array<Int> {}
			extension Optional<Array<String>> {}
			extension Dictionary<String, Int> {}
			let values: Array<Int> = []

			"""
		let expected: String = """
			extension Array<Int> {}
			extension Optional<[String]> {}
			extension Dictionary<String, Int> {}
			let values: [Int] = []

			"""

		XCTAssertEqual(try format(source), expected)
	}

	func testCodeNoRuleOwnsComesOutByteIdentical() throws {
		// Spaces, odd spacing, trailing whitespace, a missing final newline and a long line: the
		// pretty-printer would rewrite all of them.
		let source: String = "import  Foundation\n"
		+ "func   compute( a:Int ,b : Int)->Int{\n"
		+ "    let sum = a+b   \n"
		+ "  return sum * 2 + someVeryLongFunctionName(withAnArgument: sum, andAnother: sum, andYetAnotherOne: sum, andOneMore: sum)\n"
		+ "}"

		XCTAssertEqual(try format(source), source)
	}

	func testCRLFLineEndingsArePreserved() throws {
		let source: String = "internal func run() {\r\n\tguard isReady else {\r\n\t\treturn\r\n\t}\r\n\tstart()\r\n}\r\n"
		let expected: String = "internal func run() {\r\n\tguard isReady else { return }\r\n\tstart()\r\n}\r\n"

		XCTAssertEqual(try format(source), expected)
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
				internal func refresh(value: Int?, intent: Intent) -> Int? {
					guard let value else { return nil }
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
					case let .open(url): return url.count

					case let .search(query, engine): return engine.url(for: query)

					case .labeled(label, let value): return value
					}
				}
			}

			"""#

		let once: String = try format(source)
		XCTAssertEqual(once, expected)
		XCTAssertEqual(try format(once), once)
	}
}
