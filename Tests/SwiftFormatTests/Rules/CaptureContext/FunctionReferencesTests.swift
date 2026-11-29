//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// Every Avoid and Prefer example of function-references.md.
//
//===----------------------------------------------------------------------===//

@_spi(Rules) import SwiftFormat
import XCTest

final class FunctionReferencesTests: CaptureContextRuleTestCase {
	private let rules: Set<String> = [FunctionReferences.ruleName]

	private func assertFormats(_ input: String, _ expected: String, file: StaticString = #filePath, line: UInt = #line) {
		XCTAssertEqual(formatted(input, enabling: rules), expected, file: file, line: line)
		XCTAssertEqual(formatted(expected, enabling: rules), expected, "second pass", file: file, line: line)
	}

	/// Avoid: A closure that forwards its parameter
	func testAvoidAClosureThatForwardsItsParameter() {
		let source: String = """
			let items: [Item] = records.map { record in
				Item(record)
			}
			"""
		assertFormats(source, """
			let items: [Item] = records.map { record in
				Item(record)
			}
			""")
		XCTAssertFalse(findings(in: source, enabling: rules).isEmpty)
	}

	/// Avoid: A trailing closure that only creates the child
	func testAvoidATrailingClosureThatOnlyCreatesTheChild() {
		let source: String = """
			Scope(
				state: \\.toolbar,
				action: \\.toolbar
			) {
				ToolbarFeature()
			}
			"""
		assertFormats(source, """
			Scope(
				state: \\.toolbar,
				action: \\.toolbar
			) {
				ToolbarFeature()
			}
			""")
		XCTAssertFalse(findings(in: source, enabling: rules).isEmpty)
	}

	/// Avoid: A closure that only builds the view
	func testAvoidAClosureThatOnlyBuildsTheView() {
		let source: String = """
			.sheet(item: $store.scope(
				state: \\.settings,
				action: \\.settings
			)) { settingsStore in
				SettingsView(settingsStore)
			}
			"""
		assertFormats(source, """
			.sheet(item: $store.scope(
				state: \\.settings,
				action: \\.settings
			)) { settingsStore in
				SettingsView(settingsStore)
			}
			""")
		XCTAssertFalse(findings(in: source, enabling: rules).isEmpty)
	}

	/// Prefer: The initializer passed in
	func testPreferTheInitializerPassedIn() {
		let source: String = """
			let items: [Item] = records.map(Item.init)
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

	/// Prefer: A reducer's initializer as the child
	func testPreferAReducerSInitializerAsTheChild() {
		let source: String = """
			Scope(
				state: \\.toolbar,
				action: \\.toolbar,
				child: ToolbarFeature.init
			)
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

	/// Prefer: An overload named by its labels
	func testPreferAnOverloadNamedByItsLabels() {
		let source: String = """
			.sheet(
				item: $store.scope(
					state: \\.settings,
					action: \\.settings
				),
				content: SettingsView.init(_:)
			)
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

	/// Prefer: A closure where the call does more
	func testPreferAClosureWhereTheCallDoesMore() {
		let source: String = """
			Scope(
				state: \\.commandBar,
				action: \\.commandBar
			) {
				CommandBarFeature().cached()
			}
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

}

final class FunctionReferencesEdgeTests: CaptureContextRuleTestCase {
	func testOnlyClosuresThatForwardToATypeAreReported() {
		let source: String = """
			let a: [Item] = records.map { Item($0) }
			let b: [Item] = records.map { Item(record: $0) }
			let c: [Item] = records.map { viewModel.item($0) }
			let d: [Item] = records.map { item($0) }
			let e: [Item] = records.map { [weak self] in Item($0) }
			let f: [Item] = records.map { try Item($0) }
			let g: [Item] = pairs.map { Item($1, $0) }
			let h: [Item] = records.map { _ in Item() }
			let i: [Item] = records.map { Item.make($0) }
			let j: [Item] = records.map { Item($0, style: .plain) }
			"""

		XCTAssertEqual(findings(in: source, enabling: [FunctionReferences.ruleName]).map(\.message.text), [
			FunctionReferences.summary(reference: "Item.init"),
			FunctionReferences.summary(reference: "Item.init(record:)"),
			FunctionReferences.summary(reference: "Item.make"),
		])
	}
}
