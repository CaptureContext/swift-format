//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// Examples from content/style-guide/swift/guard-trivial-else-block.md.
//
//===----------------------------------------------------------------------===//

@_spi(Rules) import SwiftFormat
import _SwiftFormatTestSupport

final class GuardTrivialElseBlockTests: CaptureContextRuleTestCase {
	private var message: String { GuardTrivialElseBlock.summary }

	func testReturnNoneInABlock() {
		assertStyleFormatting(
			GuardTrivialElseBlock.self,
			input: """
				guard let pending = state.automation.pending[id] 1️⃣else {
					return .none
				}
				""",
			expected: """
				guard let pending = state.automation.pending[id] else { return .none }
				""",
			findings: [FindingSpec("1️⃣", message: message)]
		)
	}

	func testReturnNilAndBareReturnInABlock() {
		assertStyleFormatting(
			GuardTrivialElseBlock.self,
			input: """
				func examples() -> Int? {
					guard let self 1️⃣else {
						return nil
					}

					guard isEnabled 2️⃣else {
						return
					}
				}
				""",
			expected: """
				func examples() -> Int? {
					guard let self else { return nil }

					guard isEnabled else { return }
				}
				""",
			findings: [
				FindingSpec("1️⃣", message: message),
				FindingSpec("2️⃣", message: message),
			]
		)
	}

	func testContinueAndBreakInLoops() {
		assertStyleFormatting(
			GuardTrivialElseBlock.self,
			input: """
				for value in values {
					guard value.isValid 1️⃣else {
						continue
					}
					process(value)
				}

				while let event = queue.next() {
					guard event.isRelevant 2️⃣else {
						break
					}
					handle(event)
				}
				""",
			expected: """
				for value in values {
					guard value.isValid else { continue }
					process(value)
				}

				while let event = queue.next() {
					guard event.isRelevant else { break }
					handle(event)
				}
				""",
			findings: [
				FindingSpec("1️⃣", message: message),
				FindingSpec("2️⃣", message: message),
			]
		)
	}

	func testMultilineConditionsKeepTheirLayout() {
		assertStyleFormatting(
			GuardTrivialElseBlock.self,
			input: """
				guard
					input.firstCondition,
					input.secondCondition
				1️⃣else {
					return
				}
				""",
			expected: """
				guard
					input.firstCondition,
					input.secondCondition
				else { return }
				""",
			findings: [FindingSpec("1️⃣", message: message)]
		)
	}

	func testPreferredShapesAreUnchanged() {
		assertStyleUnchanged(
			GuardTrivialElseBlock.self,
			"""
			func examples() throws -> Int? {
				guard let self else { return }
				guard let self else { return nil }
				guard let pending = state.automation.pending[id] else { return .none }
				guard let self else { return fallback() }

				for value in values {
					guard value.isValid else { continue }
					guard !value.isTerminal else { break }
					process(value)
				}

				guard let self else {
					// custom logic or multiple external calls
					return nil
				}

				guard let self else {
					throw LocalError.somthingUnexpectedHappened
				}

				guard let self else {
					logger.logError("self is missing")
					service.cleanup()
					return
				}
			}
			"""
		)
	}

	/// The StyleChecker joined only unlabeled exits; measured, `continue outer` (14) is within the
	/// condition (13) plus 16.
	func testAShortLabeledContinueJoinsToo() {
		assertStyleFormatting(
			GuardTrivialElseBlock.self,
			input: """
				outer: for value in values {
					guard value.isValid 1️⃣else {
						continue outer
					}
				}
				""",
			expected: """
				outer: for value in values {
					guard value.isValid else { continue outer }
				}
				""",
			findings: [FindingSpec("1️⃣", message: message)]
		)
	}
}
