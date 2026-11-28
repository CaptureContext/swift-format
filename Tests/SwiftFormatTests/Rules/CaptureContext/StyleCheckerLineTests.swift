//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// Ported from arx-browser Packages/tools/Tests/StyleCheckerTests/LineRuleTests.swift. The sources and
// expectations are unchanged; only the harness differs.
//
//===----------------------------------------------------------------------===//

import Foundation
@_spi(Rules) import SwiftFormat
import XCTest

/// Rules read from lines: dense spans, tab indentation and documentation comments.
final class StyleCheckerLineTests: CaptureContextRuleTestCase {
	// MARK: - Dense spans

	func testDenseSpanReportsItsFirstLine() {
		let statements: [String] = (0..<DenseSpan.length).map { "\tlet value\($0) = \($0)" }
		let source: String = (["func dense() {"] + statements + ["}"]).joined(separator: "\n")

		let findings: [Finding] = self.findings(in: source, enabling: [DenseSpan.ruleName])

		XCTAssertEqual(findings.compactMap(\.location?.line), [1])
		XCTAssert(findings.first?.message.text.hasPrefix("\(DenseSpan.length + 2) lines in a row") == true)
	}

	func testShorterSpansAndBlankLinesPass() {
		let paragraph: [String] = (0..<40).map { "\tlet value\($0) = \($0)" }
		let source: String = (["func paragraphs() {"] + paragraph + [""] + paragraph + ["}"]).joined(separator: "\n")

		XCTAssert(lines(DenseSpan.self, in: source).isEmpty)
	}

	func testGuardsMayRunUninterrupted() {
		let guards: [String] = (0..<80).map { "guard value\($0) else { return }" }
		let body: [String] = guards.map { "\t\($0)" }
		let function: [String] = ["func validate() {"] + body + ["\treturn", "}"]

		XCTAssert(lines(DenseSpan.self, in: guards.joined(separator: "\n")).isEmpty)
		XCTAssert(lines(DenseSpan.self, in: function.joined(separator: "\n")).isEmpty)
	}

	func testStringLiteralContentIsNotCode() {
		let text: [String] = (0..<80).map { "  /// - Parameter line\($0): text" }
		let source: String = (["let text: String = \"\"\""] + text + ["\"\"\""]).joined(separator: "\n")

		XCTAssert(lines(DenseSpan.self, in: source).isEmpty)
		XCTAssert(lines(TabIndentation.self, in: source).isEmpty)
		XCTAssert(lines(DocumentationParameters.self, in: source).isEmpty)
	}

	// MARK: - Indentation

	func testSpacesInIndentation() {
		let source: String = [
			"func indented() {",
			"\tlet tabs: Int = 0",
			"    let spaces: Int = 0",
			"\t  let aligned: Int = 0",
			"\t/* a block comment",
			"\t   keeps its own alignment */",
			"}",
		].joined(separator: "\n")

		XCTAssertEqual(lines(TabIndentation.self, in: source), [3, 4])
		XCTAssertEqual(lines(TabIndentation.self, in: source.replacingOccurrences(of: "\n", with: "\r\n")), [3, 4])
	}

	// MARK: - Documentation

	func testSingleParameterEntries() {
		let source: String = """
			/// Return whether this folder contains a file at a given path.
			/// - parameter path: The relative path of the file to look for.
			func containsFile(at path: String) -> Bool { true }

			/// Return whether this folder contains a file at a given path.
			///
			/// - Parameters:
			///   - path: The relative path of the file to look for.
			func containsFile(at path: String) -> Bool { true }
			"""

		XCTAssertEqual(lines(DocumentationParameters.self, in: source), [2])
	}

	func testCommentsStandOffFromCodeAbove() {
		let source: String = """
			struct Client {
				/// First in its scope.
				var load: Int
				/// Needs a blank line.
				var save: Int

				/// Has one.
				var clear: Int
				// A line comment too.
				var remove: Int
				var task: Task<Void, Never>?
				/// After an optional or generic type.
				var count: Int
				var values: [Int] = [
					1,
					// Inside a list.
					2
				]
			}
			"""

		XCTAssertEqual(lines(CommentSpacing.self, in: source), [4, 9, 12])
	}
}
