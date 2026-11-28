//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// Ported from arx-browser Packages/tools/Tests/StyleCheckerTests/ControlFlowRuleTests.swift. The sources and
// expectations are unchanged; only the harness differs.
//
//===----------------------------------------------------------------------===//

import Foundation
@_spi(Rules) import SwiftFormat
import XCTest

/// The control-flow reference's own examples, wrapped in functions so they parse.
final class StyleCheckerControlFlowTests: CaptureContextRuleTestCase {
	// MARK: - Guard

	func testGuideCorrectGuardsPass() {
		let source: String = """
			func correct() throws -> Int? {
				guard let self else { return }

				guard let self
				else { return }

				guard let first = candidates.first(where: condition)
				else { throw LocalError.noMatchingCandidatesFound }

				guard let self else {
					logger.logError("self is missing")
					service.cleanup()
					return
				}

				guard let self else {
					throw LocalError.somthingUnexpectedHappened
				}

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

				guard input.someConditionThatMustBeSatisfied()
				else { return cleanup() }

				guard input.someConditionThatMustBeSatisfied() else {
					// custom logic or multiple external calls
					return
				}

				guard isNumber, isFinite
				else { return nil }

				guard
					input.firstCondition,
					input.secondCondition
				else {
					// some more work
					return
				}

				guard let self else {
					// custom logic or multiple external calls
					return nil
				}
			}
			"""

		let guardRules: Set<String> = [
			GuardConditionOnKeywordLine.ruleName,
			GuardSplitElseBlock.ruleName,
			GuardTrivialElseBlock.ruleName,
		]

		XCTAssert(ruleIDs(in: source).isDisjoint(with: guardRules))
	}

	func testFirstConditionOnTheGuardLine() {
		let source: String = """
			func wrong() -> Int? {
				guard let self,
					let firstInt,
					firstInt.isMultiple(of: 2)
				else { return nil }
			}
			"""

		XCTAssertEqual(lines(GuardConditionOnKeywordLine.self, in: source), [2])
	}

	func testMultilineElseUnderAConditionOnTheGuardLine() {
		let source: String = """
			func wrong() throws {
				guard let pattern = loadAHAPPattern(named: "ShieldTransient")
				else {
					throw Failure.couldNotLoadAHAPPPattern
				}
			}
			"""

		XCTAssertEqual(lines(GuardSplitElseBlock.self, in: source), [3])
	}

	func testTrivialExitInAnExpandedElse() {
		let source: String = """
			func wrong() -> Int? {
				guard let self else {
					return nil
				}

				for value in values {
					guard value.isValid else {
						continue
					}
				}
			}
			"""

		// The StyleChecker reported lines 2 and 7. The user's decision: a short exit in a guard that
		// fits on one line is the author's choice, in a block or not.
		XCTAssertEqual(lines(GuardTrivialElseBlock.self, in: source), [])
	}

	func testLeavesJudgementCallsAlone() {
		// The guide marks these wrong because of length and balance, which it leaves to the reader.
		let source: String = """
			func judgement() throws {
				guard let pattern = loadAHAPPattern(named: "ShieldTransient") else { return }

				guard let self
				else { throw LocalError.somthingUnexpectedHappened }
			}
			"""

		XCTAssert(ruleIDs(in: source).isEmpty)
	}

	// MARK: - If

	func testGuideCorrectIfsPass() {
		let source: String = """
			func correct() {
				if exitEarly { return }

				if isNumber, isFinite {
					work()
				} else {
					otherWork()
				}

				let isOddNumberValidAndCached = cache.contains(number)
				&& validate(number)
				&& !number.isMultiple(of: 2)

				if isOddNumberValidAndCached {
					work()
				}

				if condition {
					complexLogic()

				} else if otherCondition {
					simpleSibling()

				} else {
					otherWork()
				}
			}
			"""

		XCTAssert(ruleIDs(in: source).isEmpty)
	}

	func testMultilineConditionList() {
		let source: String = """
			func wrong() {
				if
					state.isReady,
					state.spaces.isEmpty
				{
					state.spaceMove = nil
				}

				if state.isReady,
					state.spaces.isEmpty {
					state.spaceMove = nil
				}
			}
			"""

		XCTAssertEqual(lines(IfMultilineConditions.self, in: source), [2, 9])
	}

	func testMultilineBindingListTakesTheGuardLayout() {
		let source: String = """
			func right() {
				if
					let spaceID = state.spaceMove,
					state.spaces[id: spaceID] == nil
				{
					state.spaceMove = nil
				}

				if
					case let .open(id) = state.mode,
					id == target
				{
					close()
				}
			}
			"""

		XCTAssert(ruleIDs(in: source).isEmpty)
	}

	func testExpandedChainSeparatesEveryBranch() {
		let source: String = """
			func wrong() {
				if condition {
					complexLogic()

				} else if otherCondition {
					simpleSibling()
				} else {
					otherWork()
				}
			}
			"""

		XCTAssertEqual(lines(IfChainSeparation.self, in: source), [7])
	}

	func testTernaryPreferredToAOneLineIfExpression() {
		let source: String = """
			let output: String = if forceUppercase { string.uppercased() } else { string }
			let mode: Mode? = if case let .copy(mode) = item { mode } else { nil }
			let value = forceUppercase ? string.uppercased() : string
			"""

		XCTAssertEqual(lines(IfExpressionAssignment.self, in: source), [1])
	}

	// MARK: - Switch

	func testGuideCorrectSwitchesPass() {
		let source: String = """
			func correct() {
				switch self {
				case .normal: .normal
				case .custom: .custom
				}

				switch action {
				case .someWork:
					someWork()
				case .someOtherWork:
					someOtherWork()
				}

				switch action {
				case .someWork1:
					someWork1()

				case .someWork2:
					someWork2()

				case .someWork3:
					// a comment above the case keeps the blank line before it
					someWork3()
				}

				let value: Int = switch input {
				case .zero: 0
				case .one: 1
				case .max: .max
				}
			}
			"""

		XCTAssert(ruleIDs(in: source).isEmpty)
	}

	func testExpandedSwitchSeparatesEveryCase() {
		let source: String = """
			func wrong() {
				switch action {
				case .someWork1:
					someWork1()

				case .someWork2:
					someWork2()
				case .someWork3:
					someWork3()

				// The comment belongs to the case, so the blank line before it counts.
				case .someWork4:
					someWork4()
				}
			}
			"""

		XCTAssertEqual(lines(SwitchCaseSeparation.self, in: source), [8])
	}
}
