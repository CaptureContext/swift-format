//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// Every Avoid and Prefer example of struct-initializers.md. A struct relying on the memberwise
// initializer gets it written out.
//
//===----------------------------------------------------------------------===//

@_spi(Rules) import SwiftFormat
import XCTest

final class StructInitializersTests: CaptureContextRuleTestCase {
	private let rules: Set<String> = [StructInitializers.ruleName]

	private func assertFormats(_ input: String, _ expected: String, file: StaticString = #filePath, line: UInt = #line) {
		XCTAssertEqual(formatted(input, enabling: rules), expected, file: file, line: line)
		XCTAssertEqual(formatted(expected, enabling: rules), expected, "second pass", file: file, line: line)
	}

	/// Avoid: Defaults on stored properties
	func testAvoidDefaultsOnStoredProperties() {
		let source: String = """
			public struct Profile {
				public var name: String = ""
				public var isPrivate: Bool = false
			}
			"""
		assertFormats(source, """
			public struct Profile {
				public var name: String
				public var isPrivate: Bool

				internal init(
					name: String = "",
					isPrivate: Bool = false
				) {
					self.name = name
					self.isPrivate = isPrivate
				}
			}
			""")
		XCTAssertFalse(findings(in: source, enabling: rules).isEmpty)
	}

	/// Avoid: Relying on the memberwise initializer
	func testAvoidRelyingOnTheMemberwiseInitializer() {
		let source: String = """
			public struct Profile {
				public var name: String
				public var isPrivate: Bool
			}
			"""
		assertFormats(source, """
			public struct Profile {
				public var name: String
				public var isPrivate: Bool

				internal init(
					name: String,
					isPrivate: Bool
				) {
					self.name = name
					self.isPrivate = isPrivate
				}
			}
			""")
		XCTAssertFalse(findings(in: source, enabling: rules).isEmpty)
	}

	/// Avoid: Assigning without self
	func testAvoidAssigningWithoutSelf() {
		let source: String = """
			public struct Profile {
				public var name: String
				public var isPrivate: Bool

				public init(
					name newName: String,
					isPrivate newIsPrivate: Bool
				) {
					name = newName
					isPrivate = newIsPrivate
				}
			}
			"""
		assertFormats(source, """
			public struct Profile {
				public var name: String
				public var isPrivate: Bool

				public init(
					name newName: String,
					isPrivate newIsPrivate: Bool
				) {
					self.name = newName
					self.isPrivate = newIsPrivate
				}
			}
			""")
		XCTAssertFalse(findings(in: source, enabling: rules).isEmpty)
	}

	/// Avoid: A second initializer repeating the assignments
	func testAvoidASecondInitializerRepeatingTheAssignments() {
		let source: String = """
			extension Profile {
				public init(guestNamed name: String) {
					self.name = name
					self.isPrivate = true
				}
			}
			"""
		assertFormats(source, """
			extension Profile {
				public init(guestNamed name: String) {
					self.name = name
					self.isPrivate = true
				}
			}
			""")
		XCTAssertFalse(findings(in: source, enabling: rules).isEmpty)
	}

	/// Prefer: One designated initializer with defaults
	func testPreferOneDesignatedInitializerWithDefaults() {
		let source: String = """
			public struct Profile {
				public var name: String
				public var isPrivate: Bool

				public init(
					name: String = "",
					isPrivate: Bool = false
				) {
					self.name = name
					self.isPrivate = isPrivate
				}
			}
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

	/// Prefer: A convenience initializer calling the designated one
	func testPreferAConvenienceInitializerCallingTheDesignatedOne() {
		let source: String = """
			extension Profile {
				public init(guestNamed name: String) {
					self.init(
						name: name,
						isPrivate: true
					)
				}
			}
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

	/// Prefer: An initializer that derives a property
	func testPreferAnInitializerThatDerivesAProperty() {
		let source: String = """
			public struct Bookmark {
				public var url: URL
				public var title: String

				public init(
					url: URL,
					title: String? = nil
				) {
					self.url = url
					self.title = title ?? url.absoluteString
				}
			}
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

}

final class StructInitializersExemptionTests: CaptureContextRuleTestCase {
	private let rules: Set<String> = [StructInitializers.ruleName]

	func testWrappedConstantAndPrivatePropertiesAreLeftOut() {
		let source: String = """
			internal struct CounterView: View {
				@SwiftUI.State
				private var count: Int = 0

				@Dependency(\\.continuousClock)
				private var clock

				private let id: UUID = .init()
				private var cache: [String: Int] = [:]

				private let title: String

				internal init(title: String) {
					self.title = title
				}

				internal var body: some View { Text(title) }
			}

			private struct Row {
				var name: String = ""
			}

			@ObservableState
			internal struct State {
				internal var count: Int = 0
			}
			"""

		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

	func testSelfIsNotAddedWhereANameIsShadowed() {
		let source: String = """
			internal struct Profile {
				internal var name: String
				internal var count: Int

				internal init(name: String, count: Int) {
					var count = count
					count += 1
					self.name = name
					self.count = count
				}
			}
			"""

		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

	func testAMemberwiseInitializerInAnExtensionCounts() {
		let source: String = """
			internal struct Profile {
				internal var name: String
			}

			extension Profile {
				internal init(name: String) {
					self.name = name
				}
			}
			"""

		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}
}
