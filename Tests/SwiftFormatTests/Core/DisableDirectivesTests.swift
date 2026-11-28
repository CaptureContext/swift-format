//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format: `// format:` comments.
//
//===----------------------------------------------------------------------===//

@_spi(Rules) import SwiftFormat
import XCTest

final class DisableDirectivesTests: CaptureContextRuleTestCase {
	private let operatorRule: Set<String> = [TrailingOperator.ruleName]

	/// Lines with a `+` that ends its line, numbered 1… in `source`.
	private func reported(
		_ source: String,
		configured: Set<String>
	) -> [Int] {
		findings(in: source, enabling: configured)
			.filter { $0.category.description == TrailingOperator.ruleName }
			.compactMap(\.location?.line)
	}

	// MARK: - Line scope

	func testDisableNextCoversTheWholeStatementOnTheNextLine() {
		let source: String = """
			// format:disable:next trailing-operator
			let a: Int = b +
			c
			let d: Int = e +
			f
			"""

		XCTAssertEqual(formatted(source, enabling: operatorRule), """
			// format:disable:next trailing-operator
			let a: Int = b +
			c
			let d: Int = e
			+ f
			""")
		XCTAssertEqual(reported(source, configured: operatorRule), [4])
	}

	func testDisableThisAndPrevious() {
		let source: String = """
			let a: Int = b + // format:disable:this trailing-operator
			c
			let d: Int = e +
			// format:disable:previous trailing-operator
			f
			"""

		XCTAssertEqual(reported(source, configured: operatorRule), [])
	}

	func testEnableNextTurnsOnARuleTheConfigurationLeavesOff() {
		let source: String = """
			// format:enable:next trailing-operator
			let a: Int = b +
			c
			let d: Int = e +
			f
			"""

		XCTAssertEqual(reported(source, configured: []), [2])
		XCTAssertEqual(formatted(source, enabling: []), """
			// format:enable:next trailing-operator
			let a: Int = b
			+ c
			let d: Int = e +
			f
			""")
	}

	// MARK: - disable and enable

	func testDisableAndEnableAreStateless() {
		let source: String = """
			// format:disable trailing-operator
			let a: Int = b +
			c
			// format:disable trailing-operator
			// format:enable trailing-operator
			let d: Int = e +
			f
			"""

		// A second disable doesn't need a second enable.
		XCTAssertEqual(reported(source, configured: operatorRule), [6])
	}

	func testARegionRunsToTheEndOfTheFileOnly() {
		XCTAssertEqual(reported("""
			// format:disable trailing-operator
			let a: Int = b +
			c
			""", configured: operatorRule), [])

		// Another file starts from the configuration again.
		XCTAssertEqual(reported("""
			let a: Int = b +
			c
			""", configured: operatorRule), [1])
	}

	func testKeywordsAndSeparators() {
		let source: String = """
			// format:disable ternary-indentation, trailing-operator
			let a: Int = b +
			c
			// format:enable configured
			let d: Int = e +
			f
			// format:disable all
			let g: Int = h +
			i
			// format:enable
			let j: Int = k +
			l
			"""

		XCTAssertEqual(reported(source, configured: operatorRule), [5, 11])
	}

	// MARK: - stash and restore

	func testStashAndRestoreAStashedRule() {
		let source: String = """
			// format:stash trailing-operator
			let a: Int = b +
			c
			// format:restore trailing-operator
			let d: Int = e +
			f
			"""

		XCTAssertEqual(reported(source, configured: operatorRule), [5])
	}

	func testRestoreOnlyBringsBackStashedRules() {
		// trailing-operator was disabled, not stashed: `restore all` leaves it off.
		let source: String = """
			// format:disable trailing-operator
			// format:restore all
			let a: Int = b +
			c
			"""

		XCTAssertEqual(reported(source, configured: operatorRule), [])
	}

	func testStashOnlyTakesActiveRules() {
		// trailing-operator is off in the configuration, so `stash active` doesn't take it, and
		// `restore` doesn't turn it on.
		let source: String = """
			// format:stash active
			// format:restore all
			let a: Int = b +
			c
			"""

		XCTAssertEqual(reported(source, configured: []), [])
	}

	func testRestoreLastUndoesTheLastStash() {
		let source: String = """
			// format:stash trailing-operator
			// format:stash ternary-indentation
			// format:restore last
			let a: Int = b +
			c
			// format:restore
			let d: Int = e +
			f
			"""

		// The last stash took only ternary-indentation; trailing-operator comes back on `restore`.
		XCTAssertEqual(reported(source, configured: [TrailingOperator.ruleName, TernaryIndentation.ruleName]), [7])
	}

	func testStashActiveAndRestoreAll() {
		let source: String = """
			// format:stash active
			let a: Int = b +
			c
			// format:enable trailing-operator
			// format:stash trailing-operator
			// format:restore all
			let d: Int = e +
			f
			"""

		XCTAssertEqual(reported(source, configured: operatorRule), [7])
	}

	// MARK: - Not directives

	func testOtherCommentsAreNotDirectives() {
		let source: String = """
			// format: this is prose
			let a: Int = b +
			c
			"""

		XCTAssertEqual(reported(source, configured: operatorRule), [2])
	}
}
