//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// Ported from arx-browser Packages/tools/Tests/StyleCheckerTests/DeclarationRuleTests.swift. The sources and
// expectations are unchanged but for `@Reducer`, now `@Feature`; only the harness differs.
//
//===----------------------------------------------------------------------===//

import Foundation
@_spi(Rules) import SwiftFormat
import XCTest

/// The declarations reference's examples.
final class StyleCheckerDeclarationTests: CaptureContextRuleTestCase {
	func testGuideCorrectDeclarationsPass() {
		let source: String = """
			@Feature
			struct CustomFeature {
				@SwiftUI.State
				private var value: Int = 0

				@Dependency(\\.someDependency)
				private var someDependency

				@Dependency(\\.someDependency1)
				var someDependency1

				@Dependency(\\.someDependency2)
				var someDependency2

				let value: Int = 0
				var object: AnyObject?

				let someView = SomeView() { $0
					.backgroundColor(.red)
					.alpha(0.8)
				}

				@inlinable
				func test() {}

				@available(
					*, deprecated,
					message: \"""
					Don't use this method,
					it's deprecated
					\"""
				)
				@objc
				func test() {}

				func run(_ operation: @escaping @MainActor () -> Void) {
					let statuses = try await Product.SubscriptionInfo.status(for: groupID)
				}
			}
			"""

		XCTAssert(ruleIDs(in: source).isEmpty)
	}

	func testAttributeOnTheDeclarationLine() {
		let source: String = """
			struct Wrong {
				@objc internal let name: String

				@Dependency(\\.uuid) private var uuid
			}
			"""

		XCTAssertEqual(lines(AttributeOwnLine.self, in: source), [2, 4])
	}

	func testAttributedDeclarationsNeedBlankLines() {
		let source: String = """
			struct Wrong {
				@Dependency(\\.someDependency1)
				var someDependency1
				@Dependency(\\.someDependency2)
				var someDependency2
				let value: Int = 0
			}
			"""

		XCTAssertEqual(lines(AttributedDeclarationSpacing.self, in: source), [4, 6])
	}

	func testImportsKeepTestableInTheirGroup() {
		let source: String = """
			import Foundation
			@testable import StyleChecker
			import Testing
			"""

		XCTAssert(ruleIDs(in: source).isEmpty)
	}

	func testUnqualifiedSwiftUIState() {
		let source: String = """
			struct Wrong: View {
				@State
				private var value: Int = 0
			}
			"""

		XCTAssertEqual(lines(SwiftUIStateQualified.self, in: source), [2])
	}

	func testPropertyTypeInferredFromItsValue() {
		let source: String = """
			struct Wrong {
				private var canGoForward = false
				private static let page = URL(string: "https://example.com")!

				@SwiftUI.State
				private var value = 0

				func work() {
					let local = 0
				}
			}
			"""

		// A local set from a literal needs its type too (ruled 2026-11-28).
		XCTAssertEqual(lines(ExplicitPropertyType.self, in: source), [2, 3, 6, 9])
	}
}
