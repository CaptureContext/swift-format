//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// Examples from content/style-guide/swift/switch-case-separation.md.
//
//===----------------------------------------------------------------------===//

@_spi(Rules) import SwiftFormat
import _SwiftFormatTestSupport

final class SwitchCaseSeparationTests: CaptureContextRuleTestCase {
	private var message: String { SwitchCaseSeparation.message }

	func testABlankLineBeforeSomeCases() {
		assertStyleFormatting(
			SwitchCaseSeparation.self,
			input: """
				switch action {
				case .someWork1:
					someWork1()

				case .someWork2:
					someWork2()
				1️⃣case .someWork3:
					someWork3()
				}
				""",
			expected: """
				switch action {
				case .someWork1:
					someWork1()

				case .someWork2:
					someWork2()

				case .someWork3:
					someWork3()
				}
				""",
			findings: [FindingSpec("1️⃣", message: message)]
		)
	}

	func testOnlyTheComplexCaseSetApart() {
		assertStyleFormatting(
			SwitchCaseSeparation.self,
			input: """
				func handle() -> Outcome {
					switch outcome {
					case .busy: return .busy
					1️⃣case .timedOut: return .timedOut

					case let .failed(error):
						logger.logError("request failed: \\(error)")
						store.send(.retry)
						return .failed
					}
				}
				""",
			expected: """
				func handle() -> Outcome {
					switch outcome {
					case .busy: return .busy

					case .timedOut: return .timedOut

					case let .failed(error):
						logger.logError("request failed: \\(error)")
						store.send(.retry)
						return .failed
					}
				}
				""",
			findings: [FindingSpec("1️⃣", message: message)]
		)
	}

	func testACommentedCaseThatLosesItsBlankLine() {
		assertStyleFormatting(
			SwitchCaseSeparation.self,
			input: """
				switch action {
				case .someWork1:
					someWork1()

				// The comment belongs to the case below it.
				case .someWork2:
					someWork2()
				// So this case needs a blank line above its comment.
				1️⃣case .someWork3:
					someWork3()
				}
				""",
			expected: """
				switch action {
				case .someWork1:
					someWork1()

				// The comment belongs to the case below it.
				case .someWork2:
					someWork2()

				// So this case needs a blank line above its comment.
				case .someWork3:
					someWork3()
				}
				""",
			findings: [FindingSpec("1️⃣", message: message)]
		)
	}

	func testPreferredShapesAreUnchanged() {
		assertStyleUnchanged(
			SwitchCaseSeparation.self,
			"""
			func handle() -> Outcome {
				switch outcome {
				case .other: return .event(.init(state: "closed"))
				case .busy: return .busy
				case .timedOut: return .timedOut
				}

				switch outcome {
				case .busy:
					return .busy

				case .timedOut:
					return .timedOut

				case let .failed(error):
					logger.logError("request failed: \\(error)")
					store.send(.retry)
					return .failed
				}

				switch action {
				case .someWork1:
					someWork1()

				case .someWork2:
					someWork2()

				// Retried work keeps the original request's identifier.
				case .someWork3:
					someWork3()
				}
			}
			"""
		)
	}
}
