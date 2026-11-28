//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// Ported from arx-browser Packages/tools/Tests/StyleCheckerTests/OperatorRuleTests.swift. The sources and
// expectations are unchanged; only the harness differs.
//
//===----------------------------------------------------------------------===//

import Foundation
@_spi(Rules) import SwiftFormat
import XCTest

/// The calls-and-operators reference's examples, and the ternary part of control-flow.
final class StyleCheckerOperatorTests: CaptureContextRuleTestCase {
	// MARK: - Ternaries

	func testGuideCorrectTernariesPass() {
		let source: String = """
			func correct() -> Int? {
				let value = condition
				? true
				: false

				let value = condition ? true : false

				return isPrimeRequred
				? (isRandom ? primeCandidates.random() : primeCandidates.first)
				: (isRandom ? allCandidates.random() : allCandidates.first)
			}
			"""

		XCTAssert(ruleIDs(in: source).isEmpty)
	}

	func testContinuationIndentedTernary() {
		let source: String = """
			func wrong() {
				let value = condition
					? true
					: false
			}
			"""

		XCTAssertEqual(lines(TernaryIndentation.self, in: source), [3, 4])
	}

	func testUnparenthesizedNesting() {
		let source: String = """
			func wrong() {
				let value = input == .zero
				? 0 : input == .one
				? 1 : .max

				let other = isFirst ? isRandom ? a : b : c
			}
			"""

		XCTAssertEqual(lines(TernaryNesting.self, in: source), [4, 6])
	}

	// MARK: - Operators

	func testGuideCorrectOperatorChainsPass() {
		let source: String = """
			func correct() {
				let value = condition1
				&& (
					condition2
					|| condition3
					|| condition4
				)
				&& !condition5

				let f = f3
				<<< f2
				<<< f1
				<<< f0

				let value = condition1 && (condition2 || condition3)
				let f = f3 <<< f2 <<< f1 <<< f0
			}
			"""

		XCTAssert(ruleIDs(in: source).isEmpty)
	}

	func testTrailingOperators() {
		let source: String = """
			func wrong() {
				let value = condition1 && (
					condition2 ||
					condition3 ||
					condition4
				) && condition5

				let f = f3 <<<
				f2 <<<
				f1 <<<
				f0

				let value = condition ?
				true :
				false
			}
			"""

		XCTAssertEqual(lines(TrailingOperator.self, in: source), [3, 4, 8, 9, 10, 13, 14])
	}

	// MARK: - Calls

	func testGuideCorrectCallsPass() {
		let source: String = """
			func correct() {
				print(sum(2, 2))
				super.viewDidAppear(animated: animated)

				let cardView: CardView = .init(
					model: cardModel,
					style: cardStyle
				)

				someFunction(
					arg1: 0,
					arg2: 1
				)

				run(after: 2, perform: {
					work()
				})
			}

			func sendRequest(
				_ request: URLRequest,
				using session: URLSession
			) async throws -> (Data, Response) {
				try await session.data(for: request)
			}

			func sum(_ a: Int, _ b: Int) -> Int { a + b }
			"""

		XCTAssert(ruleIDs(in: source).isEmpty)
	}

	func testObjectiveCStyleAlignment() {
		let source: String = """
			func wrong() {
				someFunction(arg1: 0,
					arg2: 1)
			}

			func sendRequest(_ request: URLRequest,
				using session: URLSession) {}
			"""

		XCTAssertEqual(lines(ArgumentAlignment.self, in: source), [2, 6])
	}
}
