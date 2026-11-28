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

	func testEveryConditionGetsItsOwnLine() {
		assertStyleFormatting(
			GuardConditionOnKeywordLine.self,
			input: """
				func image() -> Data? {
					1️⃣guard let bitmap = NSBitmapImageRep(
						bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height
					), let pixels = bitmap.bitmapData
					else { return nil }

					2️⃣guard ownership.isCurrent, let view,
						!view.isHiddenOrHasHiddenAncestor, isEnabled()
					else { return nil }
				}
				""",
			expected: """
				func image() -> Data? {
					guard
						let bitmap = NSBitmapImageRep(
							bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height
						),
						let pixels = bitmap.bitmapData
					else { return nil }

					guard
						ownership.isCurrent,
						let view,
						!view.isHiddenOrHasHiddenAncestor,
						isEnabled()
					else { return nil }
				}
				""",
			findings: [
				FindingSpec("1️⃣", message: message),
				FindingSpec("2️⃣", message: message),
			]
		)
	}

	/// From arx-browser: the closure was indented against the list, not against `guard`, so its
	/// lines keep their place once the condition moves.
	func testAClosureIndentedAgainstTheListKeepsItsPlace() {
		assertStyleFormatting(
			GuardConditionOnKeywordLine.self,
			input: """
				func reset() -> Bool {
					1️⃣guard windows.allSatisfy({ window in
							window.isIdle
						}),
						peeks.isEmpty
					else { return false }
				}
				""",
			expected: """
				func reset() -> Bool {
					guard
						windows.allSatisfy({ window in
							window.isIdle
						}),
						peeks.isEmpty
					else { return false }
				}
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
