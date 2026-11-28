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
	private func message(_ statement: String) -> String {
		GuardTrivialElseBlock.summary(statement: statement)
	}

	/// The user's decision: where the guard fits on one line, the block and the one-liner are both
	/// the author's choice, for any short exit. Neither is rewritten or reported.
	func testAShortExitIsTheAuthorsChoiceWhereTheGuardFits() {
		assertStyleUnchanged(
			GuardTrivialElseBlock.self,
			"""
			func examples() -> Int? {
				guard first > 0 else { return 0 }

				guard first > 0 else {
					return 0
				}

				guard let pending = state.automation.pending[id] else {
					return .none
				}

				guard let self else {
					return nil
				}

				guard isEnabled else {
					return
				}

				for value in values {
					guard value.isValid else {
						continue
					}
				}

				outer: for value in values {
					guard value.isValid else {
						continue outer
					}
				}
			}
			"""
		)
	}

	func testAShortExitOfAGuardTooLongForOneLineGoesBelowTheCondition() {
		assertStyleFormatting(
			GuardTrivialElseBlock.self,
			input: """
				guard let first = candidates.first(where: { $0.isEligibleForTheCurrentSelection }) 1️⃣else {
					return nil
				}
				""",
			expected: """
				guard let first = candidates.first(where: { $0.isEligibleForTheCurrentSelection })
				else { return nil }
				""",
			findings: [FindingSpec("1️⃣", message: message("return nil"))]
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
			findings: [FindingSpec("1️⃣", message: message("return"))]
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
}
