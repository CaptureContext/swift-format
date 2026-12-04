//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// Every Avoid and Prefer example of type-layout.md. Avoid examples are put in order.
//
//===----------------------------------------------------------------------===//

@_spi(Rules) import SwiftFormat
import XCTest

final class TypeLayoutTests: CaptureContextRuleTestCase {
	private let rules: Set<String> = [TypeLayout.ruleName]

	private func assertFormats(_ input: String, _ expected: String, file: StaticString = #filePath, line: UInt = #line) {
		XCTAssertEqual(formatted(input, enabling: rules), expected, file: file, line: line)
		XCTAssertEqual(formatted(expected, enabling: rules), expected, "second pass", file: file, line: line)
	}

	/// Avoid: Methods before stored properties
	func testAvoidMethodsBeforeStoredProperties() {
		let source: String = """
			public struct Download {
				public func cancel() { ___ }

				public var url: URL
				public var progress: Double
			}
			"""
		assertFormats(source, """
			public struct Download {
				public var url: URL
				public var progress: Double

				public func cancel() { ___ }
			}
			""")
		XCTAssertFalse(findings(in: source, enabling: rules).isEmpty)
	}

	/// Avoid: An initializer after computed properties
	func testAvoidAnInitializerAfterComputedProperties() {
		let source: String = """
			public struct Download {
				public var url: URL
				public var progress: Double

				public var isFinished: Bool { progress >= 1 }

				public init(
					url: URL,
					progress: Double = 0
				) { ___ }
			}
			"""
		assertFormats(source, """
			public struct Download {
				public var url: URL
				public var progress: Double

				public init(
					url: URL,
					progress: Double = 0
				) { ___ }

				public var isFinished: Bool { progress >= 1 }
			}
			""")
		XCTAssertFalse(findings(in: source, enabling: rules).isEmpty)
	}

	/// Avoid: An operator implementation at the bottom
	func testAvoidAnOperatorImplementationAtTheBottom() {
		let source: String = """
			public struct Version: Equatable {
				public var major: Int
				public var minor: Int

				public static func == (lhs: Self, rhs: Self) -> Bool { ___ }
			}
			"""
		assertFormats(source, """
			public struct Version: Equatable {
				public static func == (lhs: Self, rhs: Self) -> Bool { ___ }

				public var major: Int
				public var minor: Int
			}
			""")
		XCTAssertFalse(findings(in: source, enabling: rules).isEmpty)
	}

	/// Avoid: A nested type before the enum's cases
	func testAvoidANestedTypeBeforeTheEnumSCases() {
		let source: String = """
			public enum Placement {
				public struct Offset {}

				case leading
				case trailing(Offset)
			}
			"""
		assertFormats(source, """
			public enum Placement {
				public struct Offset {}

				case leading
				case trailing(Offset)
			}
			""")
		XCTAssertFalse(findings(in: source, enabling: rules).isEmpty)
	}

	/// Avoid: A class open to subclassing by default
	func testAvoidAClassOpenToSubclassingByDefault() {
		let source: String = """
			internal class ImageCache {}
			"""
		assertFormats(source, """
			internal class ImageCache {}
			""")
		XCTAssertFalse(findings(in: source, enabling: rules).isEmpty)
	}

	/// Prefer: Stored, initializers, computed, then methods
	func testPreferStoredInitializersComputedThenMethods() {
		let source: String = """
			public struct Download {
				public var url: URL
				public var progress: Double

				public init(
					url: URL,
					progress: Double = 0
				) {
					self.url = url
					self.progress = progress
				}

				public var isFinished: Bool { progress >= 1 }

				public func cancel() { ___ }
			}
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

	/// Prefer: An operator implementation first
	func testPreferAnOperatorImplementationFirst() {
		let source: String = """
			public struct Version: Equatable, Hashable {
				public static func == (lhs: Self, rhs: Self) -> Bool { ___ }

				public var major: Int
				public var minor: Int

				public init(
					major: Int,
					minor: Int
				) {
					self.major = major
					self.minor = minor
				}

				public func hash(into hasher: inout Hasher) { ___ }
			}
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

	/// Prefer: Cases first, then nested types
	func testPreferCasesFirstThenNestedTypes() {
		let source: String = """
			public enum Placement {
				case leading
				case trailing(Offset)

				public struct Offset {}
			}
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

	/// Prefer: Plain stored properties, then wrapped ones
	func testPreferPlainStoredPropertiesThenWrappedOnes() {
		let source: String = """
			internal struct TabView: View {
				private let tab: Tab

				@SwiftUI.State
				private var isHovered: Bool = false

				@Environment(\\.colorScheme)
				private var colorScheme

				internal init(tab: Tab) {
					self.tab = tab
				}

				internal var body: some View { ___ }
			}
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

	/// Prefer: A final class with its overrides after the initializers
	func testPreferAFinalClassWithItsOverridesAfterTheInitializers() {
		let source: String = """
			internal final class TabCell: NSTableCellView {
				private let titleLabel: NSTextField

				internal override init(frame: NSRect) {
					self.titleLabel = .init(labelWithString: "")
					super.init(frame: frame)
				}

				internal required init?(coder: NSCoder) { nil }

				internal override func layout() { ___ }

				internal var title: String { titleLabel.stringValue }

				internal func configure(with tab: Tab) { ___ }
			}
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

	/// Prefer: Helpers and local extensions at the end
	func testPreferHelpersAndLocalExtensionsAtTheEnd() {
		let source: String = """
			internal struct Download {}

			extension Download {
				internal enum Phase {}
			}

			extension URL {
				internal var isDownloadable: Bool { ___ }
			}
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

}

final class TypeLayoutExemptionTests: CaptureContextRuleTestCase {
	func testSubclassedAndOpenClassesNeedNoFinal() {
		let source: String = """
			internal class Base {}
			internal final class Child: Base {}
			open class Open {}
			internal class Other {}
			"""

		XCTAssertEqual(lines(TypeLayout.self, in: source), [4])
	}

	func testUnplacedMembersAndOverridesKeepTheirPlaces() {
		let source: String = """
			internal final class Cell: NSView {
				internal typealias Model = Tab
				private let label: NSTextField
				internal struct Style {}
				internal override init(frame: NSRect) { fatalError() }
				internal override func layout() {}
				internal subscript(index: Int) -> Int { index }
				internal var title: String { label.stringValue }
				internal func hash(into hasher: inout Hasher) {}
				internal func configure() {}
				deinit {}
			}
			"""

		XCTAssertEqual(lines(TypeLayout.self, in: source), [])
	}
}
