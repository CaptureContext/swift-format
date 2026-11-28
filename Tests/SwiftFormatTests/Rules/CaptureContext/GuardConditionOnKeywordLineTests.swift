//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// Examples from content/style-guide/swift/guard-condition-on-keyword-line.md.
//
//===----------------------------------------------------------------------===//

@_spi(Rules) import SwiftFormat
import _SwiftFormatTestSupport

final class GuardConditionOnKeywordLineTests: CaptureContextRuleTestCase {
	private var message: String { GuardConditionOnKeywordLine.summary }

	func testFirstConditionOnTheGuardLine() {
		assertStyleFormatting(
			GuardConditionOnKeywordLine.self,
			input: """
				1️⃣guard let self,
					let firstInt,
					firstInt.isMultiple(of: 2)
				else { return nil }
				""",
			expected: """
				guard
					let self,
					let firstInt,
					firstInt.isMultiple(of: 2)
				else { return nil }
				""",
			findings: [FindingSpec("1️⃣", message: message)]
		)
	}

	func testConditionsAlignedUnderTheFirstWithSpaces() {
		assertStyleFormatting(
			GuardConditionOnKeywordLine.self,
			input: """
				1️⃣guard let self,
				      let firstInt,
				      firstInt.isMultiple(of: 2)
				else { return nil }
				""",
			expected: """
				guard
					let self,
					let firstInt,
					firstInt.isMultiple(of: 2)
				else { return nil }
				""",
			findings: [FindingSpec("1️⃣", message: message)]
		)
	}

	func testFirstConditionOnTheGuardLineWithABlockElse() {
		assertStyleFormatting(
			GuardConditionOnKeywordLine.self,
			input: """
				func run() {
					1️⃣guard let session,
						session.isActive
					else {
						logger.logError("session is not active")
						service.cleanup()
						return
					}
				}
				""",
			expected: """
				func run() {
					guard
						let session,
						session.isActive
					else {
						logger.logError("session is not active")
						service.cleanup()
						return
					}
				}
				""",
			findings: [FindingSpec("1️⃣", message: message)]
		)
	}

	func testTwoLinesOfConditionsWithElseOnTheLast() {
		assertStyleFormatting(
			GuardConditionOnKeywordLine.self,
			input: """
				1️⃣guard let request = pending[id],
					request.isCancellable else { return .none }
				""",
			expected: """
				guard
					let request = pending[id],
					request.isCancellable
				else { return .none }
				""",
			findings: [FindingSpec("1️⃣", message: message)]
		)
	}

	func testAConditionsContinuationLinesMoveWithIt() {
		assertStyleFormatting(
			GuardConditionOnKeywordLine.self,
			input: """
				1️⃣guard let request = pending.first(where: {
					$0.id == id
				}),
					request.isCancellable
				else { return .none }
				""",
			expected: """
				guard
					let request = pending.first(where: {
						$0.id == id
					}),
					request.isCancellable
				else { return .none }
				""",
			findings: [FindingSpec("1️⃣", message: message)]
		)
	}

	func testPreferredShapesAreUnchanged() {
		assertStyleUnchanged(
			GuardConditionOnKeywordLine.self,
			"""
			func examples() throws -> Int? {
				guard
					let self,
					let firstInt,
					firstInt.isMultiple(of: 2)
				else { return nil }

				guard
					let self,
					let firstInt,
					firstInt.isMultiple(of: 2)
				else {
					logger.logError("something went wrong")
					service.cleanup()
					throw LocalError.unexpectedFailure
				}

				guard
					let request = pending[id],
					request.isCancellable
				else { return .none }

				let windowsMatch: Bool = request.matches(state.main, state.windows, closing: tabID)
				let peeksAreIdle: Bool = request.peeksAreIdle(state.peeks, closing: tabID)
				guard
					windowsMatch,
					peeksAreIdle
				else { return .none }

				guard isNumber, isFinite
				else { return nil }
			}
			"""
		)
	}
}
