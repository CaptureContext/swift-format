//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// The guide's `.editorconfig` asks for trimmed trailing whitespace and a final newline; with the
// pretty-printer bypassed, two rules do what the printer did.
//
//===----------------------------------------------------------------------===//

@_spi(Rules) import SwiftFormat
import XCTest
import _SwiftFormatTestSupport

final class TrailingWhitespaceTests: CaptureContextRuleTestCase {
	private var message: String { TrailingWhitespace.summary }

	func testTrailingSpacesTabsAndWhitespaceOnlyLines() {
		assertStyleFormatting(
			TrailingWhitespace.self,
			input: "func run() {1️⃣  \n\tlet value: Int = 0 // why2️⃣\t \n3️⃣\t\t\n\t/// Docs.4️⃣ \n\tprint(value)5️⃣\t\n}\n",
			expected: "func run() {\n\tlet value: Int = 0 // why\n\n\t/// Docs.\n\tprint(value)\n}\n",
			findings: [
				FindingSpec("1️⃣", message: message),
				FindingSpec("2️⃣", message: message),
				FindingSpec("3️⃣", message: message),
				FindingSpec("4️⃣", message: message),
				FindingSpec("5️⃣", message: message),
			]
		)
	}

	func testWhitespaceInsideStringsAndBlockCommentsStays() {
		let source: String = "let text: String = \"\"\"\n\tline with spaces  \n\t\"\"\"\n/* a block  \n   comment */\n"

		XCTAssertEqual(formatted(source, enabling: [TrailingWhitespace.ruleName]), source)
		XCTAssertEqual(lines(TrailingWhitespace.self, in: source), [])
	}

	func testTheLastLineWithoutANewline() {
		XCTAssertEqual(formatted("let value: Int = 0  ", enabling: [TrailingWhitespace.ruleName]), "let value: Int = 0")
	}
}

final class FinalNewlineTests: CaptureContextRuleTestCase {
	func testAMissingFinalNewlineIsAdded() {
		XCTAssertEqual(formatted("let value: Int = 0", enabling: [FinalNewline.ruleName]), "let value: Int = 0\n")
		XCTAssertEqual(lines(FinalNewline.self, in: "let value: Int = 0"), [1])
	}

	func testBlankLinesAtTheEndAreRemoved() {
		XCTAssertEqual(formatted("let value: Int = 0\n\n\n", enabling: [FinalNewline.ruleName]), "let value: Int = 0\n")
	}

	func testACommentAtTheEndKeepsItsPlace() {
		XCTAssertEqual(formatted("let value: Int = 0\n// The end.", enabling: [FinalNewline.ruleName]), "let value: Int = 0\n// The end.\n")
	}

	func testTheFilesLineBreakKindIsKept() {
		XCTAssertEqual(formatted("let a: Int = 0\r\nlet b: Int = 1", enabling: [FinalNewline.ruleName]), "let a: Int = 0\r\nlet b: Int = 1\r\n")
	}

	func testCorrectAndEmptyFilesAreUnchanged() {
		XCTAssertEqual(Array(formatted("foo()\r\n", enabling: [FinalNewline.ruleName]).utf8), Array("foo()\r\n".utf8))
		XCTAssertEqual(formatted("let value: Int = 0\n", enabling: [FinalNewline.ruleName]), "let value: Int = 0\n")
		XCTAssertEqual(formatted("", enabling: [FinalNewline.ruleName]), "")
		XCTAssertEqual(lines(FinalNewline.self, in: "let value: Int = 0\n"), [])
	}
}

final class CommentSpacingDirectiveTests: CaptureContextRuleTestCase {
	func testDirectiveCommentsAreNotComments() {
		let source: String = """
			internal func run() {
				let value: Int = condition ?
					first :
					second
				// format:restore last
				let other: Int = 1
				// format:disable:next argument-layout
				call(a: 1, b: 2)
				// swift-format-ignore: argument-layout
				call(a: 1, b: 2)
				// format:adjust argument-layout inline-labeled-arguments:2
				// A note under a directive.
				call(a: 1, b: 2)
				call(a: 1, b: 2) // format:disable:this argument-layout
				// A note after a trailing directive.
				call(a: 1, b: 2)

				// A note after a blank line.
				// format:disable:next argument-layout
				call(a: 1, b: 2)
			}
			"""

		// Lines 12 and 15 are judged as if the directives weren't there: a note right after code.
		XCTAssertEqual(lines(CommentSpacing.self, in: source), [12, 15])
	}
}

final class CommentSpacingSectionMarkTests: CaptureContextRuleTestCase {
	func testASectionMarkStandsOffOnBothSides() {
		let source: String = """
			public struct Download {
				// MARK: - Storage

				public var url: URL

				// MARK: - Actions
				public func cancel() {}

				// MARK: - Empty
			}
			"""

		XCTAssertEqual(
			findings(in: source, enabling: [CommentSpacing.ruleName]).map { "\($0.location?.line ?? 0): \($0.message.text)" },
			["6: \(CommentSpacing.markSummary)"]
		)
	}
}
