//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// Examples from content/style-guide/swift/attributed-declaration-spacing.md.
//
//===----------------------------------------------------------------------===//

@_spi(Rules) import SwiftFormat
import _SwiftFormatTestSupport

final class AttributedDeclarationSpacingTests: CaptureContextRuleTestCase {
	private let before: String = "An attributed declaration needs a blank line before it."
	private let after: String = "A declaration after an attributed one needs a blank line before it."

	func testStackedDependencies() {
		assertStyleFormatting(
			AttributedDeclarationSpacing.self,
			input: """
				internal struct Feature {
					@Dependency(\\.someDependency1)
					private var someDependency1
					1️⃣@Dependency(\\.someDependency2)
					private var someDependency2
				}
				""",
			expected: """
				internal struct Feature {
					@Dependency(\\.someDependency1)
					private var someDependency1

					@Dependency(\\.someDependency2)
					private var someDependency2
				}
				""",
			findings: [FindingSpec("1️⃣", message: before)]
		)
	}

	func testAPlainPropertyRightAfterAnAttributedOne() {
		assertStyleFormatting(
			AttributedDeclarationSpacing.self,
			input: """
				internal struct Feature {
					@Dependency(\\.uuid)
					private var uuid
					1️⃣private let value: Int
				}
				""",
			expected: """
				internal struct Feature {
					@Dependency(\\.uuid)
					private var uuid

					private let value: Int
				}
				""",
			findings: [FindingSpec("1️⃣", message: after)]
		)
	}

	func testAnAttributedPropertyRightAfterAPlainOne() {
		assertStyleFormatting(
			AttributedDeclarationSpacing.self,
			input: """
				internal struct ContentView {
					private let title: String
					1️⃣@SwiftUI.State
					private var isExpanded: Bool = false
				}
				""",
			expected: """
				internal struct ContentView {
					private let title: String

					@SwiftUI.State
					private var isExpanded: Bool = false
				}
				""",
			findings: [FindingSpec("1️⃣", message: before)]
		)
	}

	func testAttributedMethodsNextToEachOther() {
		assertStyleFormatting(
			AttributedDeclarationSpacing.self,
			input: """
				internal final class Controller {
					@objc
					internal func refresh() {}
					1️⃣@objc
					internal func reload() {}
				}
				""",
			expected: """
				internal final class Controller {
					@objc
					internal func refresh() {}

					@objc
					internal func reload() {}
				}
				""",
			findings: [FindingSpec("1️⃣", message: before)]
		)
	}

	func testTheBlankLineGoesAboveTheDeclarationsComments() {
		assertStyleFormatting(
			AttributedDeclarationSpacing.self,
			input: """
				internal final class Controller {
					private let value: Int
					/// Reloads the page.
					1️⃣@objc
					internal func reload() {}
				}
				""",
			expected: """
				internal final class Controller {
					private let value: Int

					/// Reloads the page.
					@objc
					internal func reload() {}
				}
				""",
			findings: [FindingSpec("1️⃣", message: before)]
		)
	}

	/// From arx-browser: a statement next to an attributed local isn't a declaration, so the
	/// author's grouping stays; a declaration after it is separated.
	func testInACodeBlockOnlyDeclarationNeighboursCount() {
		assertStyleFormatting(
			AttributedDeclarationSpacing.self,
			input: """
				func signIn() {
					state.status = .signingIn
					@SharedReader(.installDate)
					var installDate
					guard installDate == nil else { return }
					@Dependency(\\.uuid)
					var uuid
					1️⃣let identifier: UUID = uuid()
				}
				""",
			expected: """
				func signIn() {
					state.status = .signingIn
					@SharedReader(.installDate)
					var installDate
					guard installDate == nil else { return }
					@Dependency(\\.uuid)
					var uuid

					let identifier: UUID = uuid()
				}
				""",
			findings: [FindingSpec("1️⃣", message: after)]
		)
	}

	func testPreferredShapesAreUnchanged() {
		assertStyleUnchanged(
			AttributedDeclarationSpacing.self,
			"""
			import Foundation
			@testable import Arx
			import XCTest

			internal struct Feature {
				@Dependency(\\.someDependency1)
				private var someDependency1

				@Dependency(\\.someDependency2)
				private var someDependency2

				private let value: Int
			}

			internal struct ContentView {
				private let title: String
				private let subtitle: String

				@SwiftUI.State
				private var isExpanded: Bool = false
			}

			internal final class Controller {
				@MainActor
				@objc
				internal func refresh() {}

				@objc
				internal func reload() {}
			}
			"""
		)
	}
}
