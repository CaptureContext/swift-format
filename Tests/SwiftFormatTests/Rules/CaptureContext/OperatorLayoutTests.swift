//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format: leading operators around multiline operands
// (trailing-operator.md).
//
//===----------------------------------------------------------------------===//

@_spi(Rules) import SwiftFormat
import XCTest
import _SwiftFormatTestSupport

final class OperatorLayoutTests: CaptureContextRuleTestCase {
	private func chained(_ operator: String) -> String {
		"`\(`operator`)` follows a multiline operand on its line; start the line with it instead."
	}

	/// The guide's avoid example, through both operator rules, comes out as its prefer example.
	func testTheGuidesExampleThroughBothOperatorRules() {
		let rules: Set<String> = [TrailingOperator.ruleName, OperatorLayout.ruleName]
		let expected: String = """
			let value = condition1
			&& (
				condition2
				|| condition3
				|| condition4
			)
			&& condition5
			"""

		XCTAssertEqual(formatted("""
			let value = condition1 && (
				condition2 ||
				condition3 ||
				condition4
			) && condition5
			""", enabling: rules), expected)
		XCTAssertEqual(formatted(expected, enabling: rules), expected)
	}

	func testFindings() {
		assertStyleFormatting(
			OperatorLayout.self,
			input: """
				let value = condition1 1️⃣&& (
					condition2
					|| condition3
				) 2️⃣&& condition5
				""",
			expected: """
				let value = condition1
				&& (
					condition2
					|| condition3
				)
				&& condition5
				""",
			findings: [
				FindingSpec("1️⃣", message: chained("&&")),
				FindingSpec("2️⃣", message: chained("&&")),
			]
		)
	}

	func testSingleLineChainsStay() {
		assertStyleUnchanged(OperatorLayout.self, """
			let value = condition1 && (condition2 || condition3)
			let total: Int = subtotal
			+ shipping
			""")
	}

	/// `!= nil` after a multiline group starts its own line too.
	func testAnOperatorAfterAMultilineGroup() {
		assertStyleFormatting(
			OperatorLayout.self,
			input: """
				#expect(
					(try? JSONDecoder().decode(
						Client.Capabilities.self,
						from: data
					)) 1️⃣!= nil
				)
				""",
			expected: """
				#expect(
					(try? JSONDecoder().decode(
						Client.Capabilities.self,
						from: data
					))
					!= nil
				)
				""",
			findings: [FindingSpec("1️⃣", message: chained("!="))]
		)
	}

}
