//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// The measured guard layout: a guard is one line when `guard … else { … }` fits in 80 characters
// from `guard`; a single `else` statement stays on one line when it is at most the condition's
// length plus 16. Examples from guard-two-line.md, guard-complex-else-block.md and
// guard-split-else-block.md, run through all five guard rules together.
//
//===----------------------------------------------------------------------===//

@_spi(Rules) import SwiftFormat
import XCTest
import _SwiftFormatTestSupport

final class GuardLayoutTests: CaptureContextRuleTestCase {
	private let guardRules: [String] = [
		GuardComplexElseBlock.ruleName,
		GuardConditionOnKeywordLine.ruleName,
		GuardSplitElseBlock.ruleName,
		GuardTrivialElseBlock.ruleName,
		GuardTwoLine.ruleName,
	]

	/// Formats `input` to `expected` with the guard rules in alphabetical and in reverse order, and
	/// checks that `expected` is left alone and reports nothing.
	private func assertGuards(
		_ input: String,
		_ expected: String,
		file: StaticString = #filePath,
		line: UInt = #line
	) {
		let rules: Set<String> = Set(guardRules)
		let reversed: [String: Int] = Dictionary(uniqueKeysWithValues: guardRules.enumerated().map { ($1, $0) })

		XCTAssertEqual(formatted(input, enabling: rules), expected, "in name order", file: file, line: line)
		XCTAssertEqual(formatted(input, enabling: rules, priorities: reversed), expected, "in reverse order", file: file, line: line)
		XCTAssertEqual(formatted(expected, enabling: rules), expected, "second pass", file: file, line: line)
		XCTAssertEqual(findings(in: expected, enabling: rules).map(\.message.text), [], file: file, line: line)
	}

	private func assertUnchanged(
		_ source: String,
		file: StaticString = #filePath,
		line: UInt = #line
	) {
		assertGuards(source, source, file: file, line: line)
	}

	// MARK: - The measurements' reference examples

	func testAnElseStatementWithinConditionPlus16StaysOnOneLine() {
		// Condition 7, statement 22: 15 longer.
		assertUnchanged("""
			guard example
			else { return elseStatement() }
			""")
	}

	func testAnElseStatementBeyondConditionPlus16GetsABlock() {
		// Condition 7, statement 32: 25 longer.
		let expected: String = """
			guard example else {
				return someLongerElseStatement()
			}
			"""

		assertGuards("""
			guard example
			else { return someLongerElseStatement() }
			""", expected)
	}

	/// The +16 measure only picks between two lines and a block: a one-line guard that fits the
	/// line stays. From golden-path.md.
	func testAOneLineGuardThatFitsStays() {
		assertUnchanged("guard example else { return someLongerElseStatement() }")
		assertUnchanged("guard let value else { throw ProcessError.nilValue }")
		assertUnchanged("guard let self else { throw LocalError.somthingUnexpectedHappened }")
	}

	/// Past the line, a one-line guard is measured: a long `else` statement gets a block.
	func testAOneLineGuardPastTheLineWithALongStatementGetsABlock() {
		assertGuards("""
			guard let self else { throw LocalError.somethingUnexpectedHappenedWhileLoadingTheSelectedProfile }
			""", """
			guard let self else {
				throw LocalError.somethingUnexpectedHappenedWhileLoadingTheSelectedProfile
			}
			""")
	}

	/// Where the guard fits on one line, a short exit is the author's choice: block or one line.
	func testAShortExitThatFitsIsTheAuthorsChoice() {
		assertUnchanged("""
			guard example else {
				return elseStatement()
			}
			""")
		assertUnchanged("guard example else { return elseStatement() }")
		assertUnchanged("""
			guard first > 0 else {
				return 0
			}
			""")
		assertUnchanged("guard first > 0 else { return 0 }")
	}

	func testAJoinedGuardOver80CharactersTakesTwoLines() {
		assertGuards("""
			func run() {
				guard let request = pendingRequests.first(where: { $0.id == requestID }) else {
					return .none
				}
			}
			""", """
			func run() {
				guard let request = pendingRequests.first(where: { $0.id == requestID })
				else { return .none }
			}
			""")
	}

	// MARK: - Three or more conditions (guard-trivial-else-block.md)

	func testThreeConditionsOnOneLineAreListed() {
		assertGuards("""
			guard isSidebarEnabled, isToolbarVisible, !isContentLoading else { return }
			""", """
			guard
				isSidebarEnabled,
				isToolbarVisible,
				!isContentLoading
			else { return }
			""")

		assertGuards("""
			guard let self, let firstInt = numbers.first, firstInt.isMultiple(of: 2) else { return nil }
			""", """
			guard
				let self,
				let firstInt = numbers.first,
				firstInt.isMultiple(of: 2)
			else { return nil }
			""")
	}

	/// From arx-browser: listed, the conditions are measured one by one, so a long exit gets its
	/// block in the same pass.
	func testThreeListedConditionsWithALongExitGetABlock() {
		assertGuards("""
			guard isAvailable, requests.count < 16, nextRequest < UInt64.max
			else { throw ChromiumDeveloperFailure.unavailable }
			""", """
			guard
				isAvailable,
				requests.count < 16,
				nextRequest < UInt64.max
			else {
				throw ChromiumDeveloperFailure.unavailable
			}
			""")
	}

	func testThreeConditionsWithABlockAreListed() {
		assertGuards("""
			guard speed > 0, rows > 0, sidebarWidth > 40 else {
				logger.logError("bad layout")
				return
			}
			""", """
			guard
				speed > 0,
				rows > 0,
				sidebarWidth > 40
			else {
				logger.logError("bad layout")
				return
			}
			""")
	}

	func testTwoConditionsAndListsStay() {
		assertUnchanged("guard isEnabled, isLoaded else { return }")
		assertUnchanged("""
			guard
				isEnabled,
				isLoaded
			else { return }
			""")
		assertUnchanged("""
			guard
				isSidebarEnabled,
				isToolbarVisible,
				!isContentLoading
			else { return }
			""")
		assertUnchanged("items.forEach { guard a, b, c else { return }; use($0) }")
	}

	// MARK: - guard-two-line.md

	func testTwoLineAvoidExamples() {
		assertGuards("""
			guard let first = candidates.first(where: condition) else { throw LocalError.noMatchingCandidatesFound }
			""", """
			guard let first = candidates.first(where: condition)
			else { throw LocalError.noMatchingCandidatesFound }
			""")

		assertGuards("""
			guard let pattern = loadAHAPPattern(named: "ShieldTransient")
			else {
				throw Failure.couldNotLoadAHAPPPattern
			}
			""", """
			guard let pattern = loadAHAPPattern(named: "ShieldTransient")
			else { throw Failure.couldNotLoadAHAPPPattern }
			""")

		assertGuards("""
			guard let self
			else { throw LocalError.somethingUnexpectedHappened }
			""", """
			guard let self else {
				throw LocalError.somethingUnexpectedHappened
			}
			""")
	}

	/// The guide's "long condition with the exit squeezed on": 93 characters, long by its name rather than its arguments.
	func testALongConditionWithTheExitSqueezedOn() {
		assertGuards("""
			guard let pattern = HapticPatternLibrary.loadShieldTransientFeedbackPattern() else { return }
			""", """
			guard let pattern = HapticPatternLibrary.loadShieldTransientFeedbackPattern()
			else { return }
			""")
	}

	/// Two labeled arguments put a call on separate lines; inside a guard that takes `guard` alone,
	/// the condition below it and `else` on its own line.
	func testAConditionWithAnExpandedCallIsLeftAlone() {
		assertUnchanged("""
			guard
				let pattern = loadAHAPPattern(
					named: "ShieldTransient",
					bundle: .module
				)
			else { return }
			""")
	}

	/// Within 80 characters a one-liner stays, whatever its weight.
	func testA78CharacterOneLinerStays() {
		assertUnchanged("""
			guard let pattern = loadAHAPPattern(named: "ShieldTransient") else { return }
			""")
	}

	func testTwoLinePreferExamples() {
		assertUnchanged("""
			func examples() throws -> Int? {
				guard let pattern = HapticPatternLibrary.loadShieldTransientFeedbackPattern()
				else { return }

				guard let first = candidates.first(where: condition)
				else { throw LocalError.noMatchingCandidatesFound }

				guard input.someConditionThatMustBeSatisfied()
				else { return cleanup() }

				guard isNumber, isFinite
				else { return nil }

				guard let self else {
					throw LocalError.somethingUnexpectedHappened
				}

				guard let self
				else { return }
			}
			""")
	}

	// MARK: - guard-complex-else-block.md

	func testComplexAvoidExamples() {
		assertGuards("""
			guard let self else { logger.logError("self is missing"); service.cleanup(); return }
			""", """
			guard let self else {
				logger.logError("self is missing")
				service.cleanup()
				return
			}
			""")

		assertGuards("""
			guard let session = sessions[id]
			else { logger.logError("no session for \\(id)"); return }
			""", """
			guard let session = sessions[id] else {
				logger.logError("no session for \\(id)")
				return
			}
			""")

		assertGuards("""
			guard
				let self,
				let firstInt,
				firstInt.isMultiple(of: 2)
			else { logger.logError("something went wrong"); service.cleanup(); throw LocalError.unexpectedFailure }
			""", """
			guard
				let self,
				let firstInt,
				firstInt.isMultiple(of: 2)
			else {
				logger.logError("something went wrong")
				service.cleanup()
				throw LocalError.unexpectedFailure
			}
			""")

		assertGuards("""
			func load() -> Int? {
				guard let self else { return nil } // The view closed while loading.
				return value
			}
			""", """
			func load() -> Int? {
				guard let self else {
					// The view closed while loading.
					return nil
				}
				return value
			}
			""")
	}

	func testComplexPreferExamples() {
		assertUnchanged("""
			func examples() throws -> Int? {
				guard let self else {
					logger.logError("self is missing")
					service.cleanup()
					return
				}

				guard let session = sessions[id] else {
					logger.logError("no session for \\(id)")
					return
				}

				guard
					let self,
					let firstInt,
					firstInt.isMultiple(of: 2)
				else {
					logger.logError("something went wrong")
					service.cleanup()
					throw LocalError.unexpectedFailure
				}

				guard let self else {
					// The view closed while the request was in flight.
					return nil
				}
			}
			""")
	}

	// MARK: - guard-split-else-block.md

	func testSplitAvoidExamples() {
		assertGuards("""
			guard let session = sessions[id]
			else {
				logger.logError("no session for \\(id)")
				return
			}
			""", """
			guard let session = sessions[id] else {
				logger.logError("no session for \\(id)")
				return
			}
			""")

		assertGuards("""
			for press in presses {
				guard SiteShortcutState.delivers(
					press,
					focusedPage: focused.map(Self.page)
				)
				else {
					store.send(.siteShortcuts(.ui(.heldKeyDropped(press.key))))
					continue
				}
			}
			""", """
			for press in presses {
				guard SiteShortcutState.delivers(
					press,
					focusedPage: focused.map(Self.page)
				) else {
					store.send(.siteShortcuts(.ui(.heldKeyDropped(press.key))))
					continue
				}
			}
			""")
	}

	func testSplitPreferExamples() {
		assertUnchanged("""
			for press in presses {
				guard let session = sessions[id] else {
					logger.logError("no session for \\(id)")
					return
				}

				guard SiteShortcutState.delivers(
					press,
					focusedPage: focused.map(Self.page)
				) else {
					store.send(.siteShortcuts(.ui(.heldKeyDropped(press.key))))
					continue
				}

				guard
					let session = sessions[id],
					session.isActive
				else {
					logger.logError("no active session for \\(id)")
					return
				}

				guard let pattern = loadAHAPPattern(named: "ShieldTransient")
				else { throw Failure.couldNotLoadAHAPPPattern }
			}
			""")
	}

	// MARK: - Findings

	func testFindingsOfTheNewRules() {
		assertFormatting(
			GuardTwoLine.self,
			input: """
				guard let first = candidates.first(where: condition) 1️⃣else { throw LocalError.noMatchingCandidatesFound }
				""",
			expected: """
				guard let first = candidates.first(where: condition)
				else { throw LocalError.noMatchingCandidatesFound }
				""",
			findings: [FindingSpec("1️⃣", message: GuardTwoLine.summary)]
		)

		var configuration: Configuration = .forTesting(enabledRule: GuardComplexElseBlock.ruleName)
		configuration.indentation = .tabs(1)
		assertFormatting(
			GuardComplexElseBlock.self,
			input: """
				guard let self
				1️⃣else { throw LocalError.somethingUnexpectedHappened }
				""",
			expected: """
				guard let self else {
					throw LocalError.somethingUnexpectedHappened
				}
				""",
			findings: [FindingSpec("1️⃣", message: GuardComplexElseBlock.summary)],
			configuration: configuration
		)
	}
}
