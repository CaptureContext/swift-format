//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// Every Avoid and Prefer example of explicit-self.md.
//
//===----------------------------------------------------------------------===//

@_spi(Rules) import SwiftFormat
import XCTest

final class ExplicitSelfGuideTests: CaptureContextRuleTestCase {
	private let rules: Set<String> = [ExplicitSelf.ruleName]

	private func assertFormats(_ input: String, _ expected: String, file: StaticString = #filePath, line: UInt = #line) {
		XCTAssertEqual(formatted(input, enabling: rules), expected, file: file, line: line)
		XCTAssertEqual(formatted(expected, enabling: rules), expected, "second pass", file: file, line: line)
	}

	/// Avoid: Bare members next to a `super` call
	func testAvoidBareMembersNextToASuperCall() {
		let source: String = """
			override func _init() {
				super._init()
				backgroundColor = .systemBackground
				layer.cornerRadius = 8
			}
			"""
		assertFormats(source, """
			override func _init() {
				super._init()
				backgroundColor = .systemBackground
				layer.cornerRadius = 8
			}
			""")
		XCTAssertFalse(findings(in: source, enabling: rules).isEmpty)
	}

	/// Avoid: Bare stored properties in an initializer
	func testAvoidBareStoredPropertiesInAnInitializer() {
		let source: String = """
			init(
				title: String,
				count: Int
			) {
				label = title
				total = count
			}
			"""
		assertFormats(source, """
			init(
				title: String,
				count: Int
			) {
				label = title
				total = count
			}
			""")
		XCTAssertFalse(findings(in: source, enabling: rules).isEmpty)
	}

	/// Prefer: Members qualified next to a `super` call
	func testPreferMembersQualifiedNextToASuperCall() {
		let source: String = """
			internal override func _init() {
				super._init()
				self.backgroundColor = .systemBackground
				self.layer.cornerRadius = 8
			}
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

	/// Prefer: With swift-declarative-configuration
	func testPreferWithSwiftDeclarativeConfiguration() {
		let source: String = """
			internal override func _init() {
				super._init()
				self.configure { $0
					.backgroundColor(.systemBackground)
				}
			}
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

	/// Prefer: Stored properties set in an initializer
	func testPreferStoredPropertiesSetInAnInitializer() {
		let source: String = """
			internal init(
				title: String,
				count: Int
			) {
				self.label = title
				self.total = count
			}
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

	/// Prefer: A struct method
	func testPreferAStructMethod() {
		let source: String = """
			internal func visibleItems() -> [Item] {
				items.filter { isVisible($0) }
			}
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

	/// Prefer: A SwiftUI view
	func testPreferASwiftUIView() {
		let source: String = """
			internal var body: some View {
				Text(title)
					.foregroundStyle(isSelected ? .primary : .secondary)
			}
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

	/// Avoid: `self` on every member of a struct, and throughout a SwiftUI view, inside their struct.
	func testAvoidSelfInAStruct() {
		let source: String = """
			internal struct List: View {
				internal var items: [Item]

				internal func visibleItems() -> [Item] {
					self.items.filter { self.isVisible($0) }
				}

				internal var body: some View {
					Text(self.title)
						.foregroundStyle(self.isSelected ? .primary : .secondary)
				}

				internal func adding(items: [Item]) -> Self {
					var copy = self
					copy.items = self.items + items
					return copy
				}

				internal init(items: [Item]) {
					self.items = items
				}
			}
			"""
		assertFormats(source, """
			internal struct List: View {
				internal var items: [Item]

				internal func visibleItems() -> [Item] {
					items.filter { isVisible($0) }
				}

				internal var body: some View {
					Text(title)
						.foregroundStyle(isSelected ? .primary : .secondary)
				}

				internal func adding(items: [Item]) -> Self {
					var copy = self
					copy.items = self.items + items
					return copy
				}

				internal init(items: [Item]) {
					self.items = items
				}
			}
			""")
		XCTAssertEqual(findings(in: source, enabling: rules).count, 4)
	}

	func testClassesKeepTheirSelf() {
		let source: String = """
			internal final class Cell: NSView {
				internal func update() {
					self.needsLayout = true
				}
			}
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

	/// A getter whose body would start with an accessor's name keeps `self.`: `{ set.count }`
	/// declares a setter. Later statements, closures and methods still drop it.
	func testSelfStaysBeforeAnAccessorNameStartingAGetter() {
		assertFormats("""
			struct Model {
				var set: Set<Int>
				var didSet: Bool
				var items: [Int]

				var count: Int {
					self.set.count
				}

				var isEmpty: Bool {
					get { self.set.isEmpty }
				}

				var flag: Bool { self.didSet }

				var total: Int {
					let base: Int = self.set.count
					return base + self.items.map { _ in self.set.count }.count
				}

				func size() -> Int {
					self.set.count
				}
			}
			""", """
			struct Model {
				var set: Set<Int>
				var didSet: Bool
				var items: [Int]

				var count: Int {
					self.set.count
				}

				var isEmpty: Bool {
					get { self.set.isEmpty }
				}

				var flag: Bool { self.didSet }

				var total: Int {
					let base: Int = set.count
					return base + items.map { _ in set.count }.count
				}

				func size() -> Int {
					set.count
				}
			}
			""")
	}

}
