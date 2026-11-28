//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// Examples from explicit-access-control.md and modifier-order.md.
//
//===----------------------------------------------------------------------===//

@_spi(Rules) import SwiftFormat
import Foundation
import SwiftParser
import SwiftSyntax
import XCTest
import _SwiftFormatTestSupport

final class DeclarationModifierTests: CaptureContextRuleTestCase {
	private func assertFixed(
		_ rule: String,
		_ input: String,
		_ expected: String,
		file: StaticString = #filePath,
		line: UInt = #line
	) {
		XCTAssertEqual(formatted(input, enabling: [rule]), expected, file: file, line: line)
		XCTAssertEqual(formatted(expected, enabling: [rule]), expected, "second pass", file: file, line: line)
		XCTAssertEqual(findings(in: expected, enabling: [rule]).map(\.message.text), [], file: file, line: line)
	}

	private func assertUnchanged(
		_ rule: String,
		_ source: String,
		file: StaticString = #filePath,
		line: UInt = #line
	) {
		assertFixed(rule, source, source, file: file, line: line)
	}

	// MARK: - explicit-access-control

	private var access: String { ExplicitAccessControl.ruleName }

	func testATypeWithoutALevel() {
		assertFixed(access, """
			struct ArxAppIntents: AppIntentsPackage {
				internal static var includedPackages: [any AppIntentsPackage.Type] { [ApplicationIntents.self] }
			}
			""", """
			internal struct ArxAppIntents: AppIntentsPackage {
				internal static var includedPackages: [any AppIntentsPackage.Type] { [ApplicationIntents.self] }
			}
			""")
	}

	func testMembersRelyingOnTheDefault() {
		assertFixed(access, """
			internal struct Profile {
				var name: String

				/// Renames the profile.
				func rename(to name: String) -> Self { self }
			}
			""", """
			internal struct Profile {
				internal var name: String

				/// Renames the profile.
				internal func rename(to name: String) -> Self { self }
			}
			""")
	}

	func testARestrictedSetterWithoutTheGettersLevel() {
		assertFixed(access, """
			internal final class Counter {
				private(set) var count: Int = 0
			}
			""", """
			internal final class Counter {
				internal private(set) var count: Int = 0
			}
			""")
	}

	func testMembersOfAnExtension() {
		assertFixed(access, """
			extension String {
				var isBlank: Bool { allSatisfy(\\.isWhitespace) }
			}
			""", """
			extension String {
				internal var isBlank: Bool { allSatisfy(\\.isWhitespace) }
			}
			""")
	}

	func testANestedTypeAndAnInitializer() {
		assertFixed(access, """
			internal struct Tab {
				@MainActor
				enum Kind {
					case pinned
					case regular
				}

				init() {}
			}
			""", """
			internal struct Tab {
				@MainActor
				internal enum Kind {
					case pinned
					case regular
				}

				internal init() {}
			}
			""")
	}

	/// Enum cases, local declarations, protocol requirements and the extension keyword take no level.
	func testDeclarationsThatTakeNoLevel() {
		assertUnchanged(access, """
			internal protocol Shape {
				var area: Double { get }
				func scaled(by factor: Double) -> Self
			}

			extension Shape {
				internal func doubled() -> Self {
					let factor: Double = 2
					struct Scale { var value: Double }
					func apply() -> Self { scaled(by: factor) }
					return apply()
				}
			}
			""")
	}

	/// In a `public extension` a member is public: writing `internal` would change it.
	func testAMemberOfAnExtensionWithALevelIsReportedOnly() {
		let source: String = """
			public extension String {
				var isBlank: Bool { allSatisfy(\\.isWhitespace) }
			}
			"""
		XCTAssertEqual(formatted(source, enabling: [access]), source)
		XCTAssertEqual(findings(in: source, enabling: [access]).map(\.message.text), [ExplicitAccessControl.extensionSummary])
	}

	func testTestsAndScriptsMayLeaveItOut() {
		assertUnchanged(access, """
			import XCTest

			final class ProfileTests: XCTestCase {
				func testRename() {}
			}
			""")
		assertUnchanged(access, """
			let arguments = CommandLine.arguments
			func run() {}
			run()
			""")
	}

	// MARK: - modifier-order

	private var order: String { ModifierOrder.ruleName }

	func testOverrideBeforeTheAccessLevel() {
		assertFixed(order, """
			override internal func viewDidMoveToWindow() {
				super.viewDidMoveToWindow()
			}
			""", """
			internal override func viewDidMoveToWindow() {
				super.viewDidMoveToWindow()
			}
			""")
	}

	func testStaticAndFinalBeforeTheAccessLevel() {
		assertFixed(order, """
			internal final class Cache {
				static public let shared: Cache = .init()
			}

			final public class Store {}
			""", """
			internal final class Cache {
				public static let shared: Cache = .init()
			}

			public final class Store {}
			""")
	}

	func testStaticBeforeOverride() {
		assertFixed(order, """
			internal final class CompactCell: Cell {
				public static override var reuseIdentifier: String { "compact" }
			}
			""", """
			internal final class CompactCell: Cell {
				public override static var reuseIdentifier: String { "compact" }
			}
			""")
	}

	func testClassBeforeTheAccessLevel() {
		assertFixed(order, """
			open class Cell {
				@MainActor
				class open var reuseIdentifier: String { "cell" }
			}
			""", """
			open class Cell {
				@MainActor
				open class var reuseIdentifier: String { "cell" }
			}
			""")
	}

	/// Modifiers the guide doesn't order keep their places; the access level still comes first.
	func testUnorderedModifiersStayInPlace() {
		assertFixed(order, """
			nonisolated private static let matching: String = ""
			""", """
			private nonisolated static let matching: String = ""
			""")
		assertUnchanged(order, """
			internal override nonisolated func copy() {}
			public required convenience init() {}
			internal private(set) lazy var cache: Cache = .init()
			""")
	}
}
