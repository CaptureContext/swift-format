//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// Examples from content/style-guide/swift/switch-case-layout.md.
//
//===----------------------------------------------------------------------===//

@_spi(Rules) import SwiftFormat
import XCTest
import _SwiftFormatTestSupport

final class SwitchCaseLayoutTests: CaptureContextRuleTestCase {
	private let switchRules: Set<String> = [SwitchCaseLayout.ruleName, SwitchCaseSeparation.ruleName]

	private func assertSwitches(
		_ input: String,
		_ expected: String,
		file: StaticString = #filePath,
		line: UInt = #line
	) {
		XCTAssertEqual(formatted(input, enabling: switchRules), expected, file: file, line: line)
		XCTAssertEqual(formatted(expected, enabling: switchRules), expected, "second pass", file: file, line: line)
		XCTAssertEqual(findings(in: expected, enabling: switchRules).map(\.message.text), [], file: file, line: line)
	}

	func testSeveralStatementsOnTheCaseLine() {
		assertSwitches("""
			switch action {
			case let .loaded(items): state.items = items; state.isLoading = false
			case .reload: state.isLoading = true; return .run { send in await send(.load) }
			}
			""", """
			switch action {
			case let .loaded(items):
				state.items = items
				state.isLoading = false
			case .reload:
				state.isLoading = true
				return .run { send in await send(.load) }
			}
			""")
	}

	/// The guide's "complex case in a compact switch": a switch the rule rewrites comes out
	/// expanded when a case is complex (three or more statements here), as the guide asks.
	func testAComplexCaseInACompactSwitch() {
		assertSwitches("""
			switch action {
			case .open: openWindow()
			case .close: closeWindow()
			case let .move(window, space):
				let frame: CGRect = layout.frame(for: window, in: space)
				window.setFrame(frame)
				store.send(.moved(window.id))
			}
			""", """
			switch action {
			case .open:
				openWindow()

			case .close:
				closeWindow()

			case let .move(window, space):
				let frame: CGRect = layout.frame(for: window, in: space)
				window.setFrame(frame)
				store.send(.moved(window.id))
			}
			""")
	}

	/// A medium switch already written so is the author's, complex case or not: the rule only
	/// expands a switch it rewrites.
	func testAMediumSwitchWithAComplexCaseStays() {
		let source: String = """
			switch action {
			case .open:
				openWindow()
			case let .move(window, space):
				let frame: CGRect = layout.frame(for: window, in: space)
				window.setFrame(frame)
				store.send(.moved(window.id))
			}
			"""
		XCTAssertEqual(formatted(source, enabling: switchRules), source)
	}

	func testAnExpandedSwitchMovesEveryBody() {
		assertSwitches("""
			func reply() -> Reply {
				switch outcome {
				case let .json(text):
					guard let event else { return .closed }

					return .event(event)

				case .other: return .event(.init(
					state: "closed"
				))
				case .busy: return .busy
				}
			}
			""", """
			func reply() -> Reply {
				switch outcome {
				case let .json(text):
					guard let event else { return .closed }

					return .event(event)

				case .other:
					return .event(.init(
						state: "closed"
					))

				case .busy:
					return .busy
				}
			}
			""")
	}

	func testPreferredShapesAreUnchanged() {
		assertStyleUnchanged(
			SwitchCaseLayout.self,
			"""
			func run() {
				switch self {
				case .normal: .normal
				case .custom: .custom
				}

				switch action {
				case let .loaded(items):
					state.items = items
					state.isLoading = false
				case .reload:
					state.isLoading = true
				}

				switch action {
				case .open:
					openWindow()

				case .close:
					closeWindow()

				case let .move(window, space):
					let frame: CGRect = layout.frame(for: window, in: space)
					window.setFrame(frame)
					store.send(.moved(window.id))
				}
			}
			"""
		)
	}

	func testFindings() {
		var configuration: Configuration = .forTesting(enabledRule: SwitchCaseLayout.ruleName)
		configuration.indentation = .tabs(1)
		assertFormatting(
			SwitchCaseLayout.self,
			input: """
				switch action {
				case .open: 1️⃣openWindow()
				case .close:
					closeWindow()
				}
				""",
			expected: """
				switch action {
				case .open:
					openWindow()
				case .close:
					closeWindow()
				}
				""",
			findings: [FindingSpec("1️⃣", message: SwitchCaseLayout.summary)],
			configuration: configuration
		)
	}

	/// `disable:next` keeps a switch's one-liners when they read better.
	func testDisableNextKeepsAnAuthorsLayout() {
		let source: String = """
			func reply() -> Reply {
				// format:disable:next switch-case-layout switch-case-separation
				switch outcome {
				case let .json(text):
					guard let event else { return .closed }

					return .event(event)

				case .other: return .closed
				case .busy: return .busy
				}
			}
			"""

		XCTAssertEqual(formatted(source, enabling: switchRules), source)
		XCTAssertEqual(findings(in: source, enabling: switchRules).map(\.message.text), [])
	}
}
