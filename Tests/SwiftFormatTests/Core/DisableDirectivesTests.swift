//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format: SwiftLint-style `// format:disable…` comments.
//
//===----------------------------------------------------------------------===//

@_spi(Rules) import SwiftFormat
import XCTest

final class DisableDirectivesTests: CaptureContextRuleTestCase {
	private let rule: Set<String> = [TrailingOperator.ruleName]

	func testDisableNextCoversTheWholeStatementOnTheNextLine() {
		let source: String = """
			// format:disable:next trailing-operator
			let a: Int = b +
			c
			let d: Int = e +
			f
			"""

		XCTAssertEqual(formatted(source, enabling: rule), """
			// format:disable:next trailing-operator
			let a: Int = b +
			c
			let d: Int = e
			+ f
			""")
		XCTAssertEqual(lines(TrailingOperator.self, in: source), [4])
	}

	func testDisableThisAndPrevious() {
		let source: String = """
			let a: Int = b + // format:disable:this trailing-operator
			c
			let d: Int = e +
			// format:disable:previous trailing-operator
			f
			"""

		XCTAssertEqual(lines(TrailingOperator.self, in: source), [])
	}

	func testARegionRunsToEnableOrTheEnd() {
		let source: String = """
			// format:disable trailing-operator
			let a: Int = b +
			c
			// format:enable trailing-operator
			let d: Int = e +
			f
			// format:disable trailing-operator
			let g: Int = h +
			i
			"""

		XCTAssertEqual(lines(TrailingOperator.self, in: source), [5])
	}

	func testCommasAllAndOtherRules() {
		let source: String = """
			// format:disable:next ternary-indentation, trailing-operator
			let a: Int = b +
			c
			// format:disable:next
			let d: Int = e +
			f
			// format:disable:next ternary-indentation
			let g: Int = h +
			i
			"""

		XCTAssertEqual(lines(TrailingOperator.self, in: source), [8])
	}

	func testOtherCommentsAreNotDirectives() {
		let source: String = """
			// format: this is prose
			let a: Int = b +
			c
			"""

		XCTAssertEqual(lines(TrailingOperator.self, in: source), [2])
	}
}
