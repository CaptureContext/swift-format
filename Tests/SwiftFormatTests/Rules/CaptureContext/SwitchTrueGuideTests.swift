//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// Every Avoid and Prefer example of switch-true.md.
//
//===----------------------------------------------------------------------===//

@_spi(Rules) import SwiftFormat
import XCTest

final class SwitchTrueGuideTests: CaptureContextRuleTestCase {
	private let rules: Set<String> = [SwitchTrue.ruleName, TernaryNesting.ruleName]

	private func assertFormats(_ input: String, _ expected: String, file: StaticString = #filePath, line: UInt = #line) {
		XCTAssertEqual(formatted(input, enabling: rules), expected, file: file, line: line)
		XCTAssertEqual(formatted(expected, enabling: rules), expected, "second pass", file: file, line: line)
	}

	/// Avoid: A chain of conditions choosing a view
	func testAvoidAChainOfConditionsChoosingAView() {
		let source: String = """
			public var body: some View {
				if store.isLoading {
					ProgressView()
				} else if store.items.isEmpty {
					ContentUnavailableView("No downloads", systemImage: "arrow.down.circle")
				} else if store.isFiltering, store.filteredItems.isEmpty {
					ContentUnavailableView.search
				} else {
					DownloadsList(store: store)
				}
			}
			"""
		assertFormats(source, """
			public var body: some View {
				if store.isLoading {
					ProgressView()
				} else if store.items.isEmpty {
					ContentUnavailableView("No downloads", systemImage: "arrow.down.circle")
				} else if store.isFiltering, store.filteredItems.isEmpty {
					ContentUnavailableView.search
				} else {
					DownloadsList(store: store)
				}
			}
			""")
		XCTAssertFalse(findings(in: source, enabling: rules).isEmpty)
	}

	/// Avoid: Nested ternaries over unrelated conditions
	func testAvoidNestedTernariesOverUnrelatedConditions() {
		let source: String = """
			let tint: Color = isDestructive ? .red : (isEnabled ? (isSelected ? .accentColor : .primary) : .secondary)
			"""
		assertFormats(source, """
			let tint: Color = isDestructive ? .red : (isEnabled ? (isSelected ? .accentColor : .primary) : .secondary)
			""")
		XCTAssertFalse(findings(in: source, enabling: rules).isEmpty)
	}

	/// Avoid: switch true where every case tests one value
	func testAvoidSwitchTrueWhereEveryCaseTestsOneValue() {
		let source: String = """
			let title: String = switch true {
			case state == .loading: "Loading"
			case state == .failed: "Failed"
			default: "Items"
			}
			"""
		assertFormats(source, """
			let title: String = switch true {
			case state == .loading: "Loading"
			case state == .failed: "Failed"
			default: "Items"
			}
			""")
		XCTAssertFalse(findings(in: source, enabling: rules).isEmpty)
	}

	/// Prefer: Conditions choosing a view
	func testPreferConditionsChoosingAView() {
		let source: String = """
			public var body: some View {
				switch true {
				case store.isLoading:
					ProgressView()
				case store.items.isEmpty:
					ContentUnavailableView("No downloads", systemImage: "arrow.down.circle")
				case store.isFiltering && store.filteredItems.isEmpty:
					ContentUnavailableView.search
				default:
					DownloadsList(store: store)
				}
			}
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

	/// Prefer: Conditions choosing a value
	func testPreferConditionsChoosingAValue() {
		let source: String = """
			let tint: Color = switch true {
			case isDestructive: .red
			case !isEnabled: .secondary
			case isSelected: .accentColor
			default: .primary
			}
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

	/// Prefer: One subject, switched on directly
	func testPreferOneSubjectSwitchedOnDirectly() {
		let source: String = """
			let title: String = switch state {
			case .loading: "Loading"
			case .failed: "Failed"
			case .loaded: "Items"
			}
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

}

final class SwitchTrueChainEdgeTests: CaptureContextRuleTestCase {
	func testOnlyChainsThatChooseAValueAreReported() {
		let source: String = """
			internal func run() {
				if a {
					start()
				} else if b {
					stop()
				} else {
					reset()
				}
			}

			internal var title: String {
				if a {
					"A"
				} else if b {
					"B"
				} else {
					"C"
				}
			}

			internal var label: String {
				if a {
					"A"
				} else if b {
					"B"
				} else if c {
					"C"
				}
				return "D"
			}

			internal func handle() {
				if a {
					start()
				} else if b {
					stop()
				} else if c {
					pause()
				} else {
					reset()
				}
			}

			internal func symbol() -> String {
				if a {
					return "a"
				} else if b {
					return "b"
				} else if c {
					return "c"
				} else {
					return "d"
				}
			}
			"""

		XCTAssertEqual(lines(SwitchTrue.self, in: source), [45])
	}
}
