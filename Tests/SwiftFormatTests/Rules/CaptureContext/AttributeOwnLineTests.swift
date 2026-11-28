//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// Examples from content/style-guide/swift/attribute-own-line.md.
//
//===----------------------------------------------------------------------===//

@_spi(Rules) import SwiftFormat
import _SwiftFormatTestSupport

final class AttributeOwnLineTests: CaptureContextRuleTestCase {
	private var message: String { AttributeOwnLine.summary }

	func testAPropertyWrapperOnThePropertyLine() {
		assertStyleFormatting(
			AttributeOwnLine.self,
			input: """
				internal struct Feature {
					1️⃣@Dependency(\\.uuid) private var uuid
				}
				""",
			expected: """
				internal struct Feature {
					@Dependency(\\.uuid)
					private var uuid
				}
				""",
			findings: [FindingSpec("1️⃣", message: message)]
		)
	}

	func testTwoAttributesOnOneLine() {
		assertStyleFormatting(
			AttributeOwnLine.self,
			input: """
				1️⃣@MainActor 2️⃣@objc internal func refresh() {}
				""",
			expected: """
				@MainActor
				@objc
				internal func refresh() {}
				""",
			findings: [
				FindingSpec("1️⃣", message: message),
				FindingSpec("2️⃣", message: message),
			]
		)
	}

	func testAttributesInFrontOfMethodsFunctionsAndTypes() {
		assertStyleFormatting(
			AttributeOwnLine.self,
			input: """
				1️⃣@objc internal func refresh() {}

				2️⃣@available(macOS 15, *) internal func pin() {}

				3️⃣@MainActor internal final class Model {}
				""",
			expected: """
				@objc
				internal func refresh() {}

				@available(macOS 15, *)
				internal func pin() {}

				@MainActor
				internal final class Model {}
				""",
			findings: [
				FindingSpec("1️⃣", message: message),
				FindingSpec("2️⃣", message: message),
				FindingSpec("3️⃣", message: message),
			]
		)
	}

	func testAnAttributeThatDoesNotStartItsLineIsReportedButNotMoved() {
		assertFormatting(
			AttributeOwnLine.self,
			input: """
				internal struct Feature { 1️⃣@Dependency(\\.uuid) private var uuid }
				""",
			expected: """
				internal struct Feature { @Dependency(\\.uuid) private var uuid }
				""",
			findings: [FindingSpec("1️⃣", message: message)]
		)
	}

	func testPreferredShapesAreUnchanged() {
		assertStyleUnchanged(
			AttributeOwnLine.self,
			#"""
			internal struct Feature {
				@Dependency(\.uuid)
				private var uuid
			}

			@MainActor
			@objc
			internal func refresh() {}

			@available(
				*, deprecated,
				message: """
				Don't use this method,
				it's deprecated
				"""
			)
			@objc
			internal func refresh() {}

			@MainActor
			internal final class Model {}

			@inlinable
			public func clamp(_ value: Double) -> Double {
				min(max(value, 0), 1)
			}
			"""#
		)
	}

	func testAttributesOutsideDeclarationsStayInline() {
		assertStyleUnchanged(
			AttributeOwnLine.self,
			"""
			@testable import Arx

			internal func run(_ operation: @escaping @MainActor () -> Void) {
				Task { @MainActor in
					operation()
				}
			}
			"""
		)
	}
}
