//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// Examples from content/style-guide/swift/trailing-operator.md.
//
//===----------------------------------------------------------------------===//

@_spi(Rules) import SwiftFormat
import _SwiftFormatTestSupport
import XCTest

final class TrailingOperatorTests: CaptureContextRuleTestCase {
	private func message(_ operator: String) -> String {
		"`\(`operator`)` ends its line; lead the continuation line with it instead."
	}

	func testTrailingLogicalOperators() {
		assertStyleFormatting(
			TrailingOperator.self,
			input: """
				let value = condition1 && (
					condition2 1️⃣||
					condition3 2️⃣||
					condition4
				) && condition5
				""",
			expected: """
				let value = condition1 && (
					condition2
					|| condition3
					|| condition4
				) && condition5
				""",
			findings: [
				FindingSpec("1️⃣", message: message("||")),
				FindingSpec("2️⃣", message: message("||")),
			]
		)
	}

	func testTrailingArithmetic() {
		assertStyleFormatting(
			TrailingOperator.self,
			input: """
				let total: Int = subtotal 1️⃣+
				shipping 2️⃣+
				tax
				""",
			expected: """
				let total: Int = subtotal
				+ shipping
				+ tax
				""",
			findings: [
				FindingSpec("1️⃣", message: message("+")),
				FindingSpec("2️⃣", message: message("+")),
			]
		)
	}

	func testTrailingNilCoalescing() {
		assertStyleFormatting(
			TrailingOperator.self,
			input: """
				let title: String = tab.customTitle 1️⃣??
				tab.pageTitle 2️⃣??
				"Untitled"
				""",
			expected: """
				let title: String = tab.customTitle
				?? tab.pageTitle
				?? "Untitled"
				""",
			findings: [
				FindingSpec("1️⃣", message: message("??")),
				FindingSpec("2️⃣", message: message("??")),
			]
		)
	}

	func testATernarySplitAfterItsOperators() {
		assertStyleFormatting(
			TrailingOperator.self,
			input: """
				let value = condition 1️⃣?
				true 2️⃣:
				false
				""",
			expected: """
				let value = condition
				? true
				: false
				""",
			findings: [
				FindingSpec("1️⃣", message: message("?")),
				FindingSpec("2️⃣", message: message(":")),
			]
		)
	}

	func testATernaryLeadsWithItsOperatorsAtTheStatementsIndentation() {
		assertStyleFormatting(
			TrailingOperator.self,
			input: """
				func value() -> Bool {
					let value = condition 1️⃣?
						true 2️⃣:
						false
					return value
				}
				""",
			expected: """
				func value() -> Bool {
					let value = condition
					? true
					: false
					return value
				}
				""",
			findings: [
				FindingSpec("1️⃣", message: message("?")),
				FindingSpec("2️⃣", message: message(":")),
			]
		)
	}

	/// The pretty-printer check in `assertFormatting` doesn't apply here: the printer itself moves
	/// the operator past the comment. This goes through the formatter as `swift-format format` does.
	func testAnOperatorBeforeACommentIsReportedButNotMoved() {
		let source: String = """
			let total: Int = subtotal + // shipping is added later
			tax
			"""

		XCTAssertEqual(formatted(source, enabling: [TrailingOperator.ruleName]), source)
		XCTAssertEqual(lines(TrailingOperator.self, in: source), [1])
	}

	func testPreferredShapesAreUnchanged() {
		assertStyleUnchanged(
			TrailingOperator.self,
			"""
			let value = condition1
			&& (
				condition2
				|| condition3
				|| condition4
			)
			&& !condition5

			let total: Int = subtotal
			+ shipping
			+ tax

			let title: String = tab.customTitle
			?? tab.pageTitle
			?? "Untitled"

			let value = condition1 && (condition2 || condition3)

			let statuses: [Product.SubscriptionInfo.Status] =
				try await Product.SubscriptionInfo.status(for: groupID)
			"""
		)
	}

	/// `<<<` isn't in the standard operator table, so the sequence stays unfolded. The rule still
	/// formats it; the pretty-printer check in `assertFormatting` can't run on unfolded sequences,
	/// so this goes through the formatter as `swift-format format` does.
	func testACustomCompositionChain() {
		let input: String = """
			let f = f3 <<<
			f2 <<<
			f1 <<<
			f0
			"""
		let expected: String = """
			let f = f3
			<<< f2
			<<< f1
			<<< f0
			"""

		XCTAssertEqual(formatted(input, enabling: [TrailingOperator.ruleName]), expected)
		XCTAssertEqual(formatted(expected, enabling: [TrailingOperator.ruleName]), expected)
		XCTAssertEqual(lines(TrailingOperator.self, in: input), [1, 2, 3])
	}
}
