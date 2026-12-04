//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// Moving members into order: type-layout and tca-feature-layout, through MemberOrder.
//
//===----------------------------------------------------------------------===//

@_spi(Rules) import SwiftFormat
import XCTest

final class MemberOrderTests: CaptureContextRuleTestCase {
	private func assertOrders(
		_ rule: String,
		_ input: String,
		_ expected: String,
		file: StaticString = #filePath,
		line: UInt = #line
	) {
		XCTAssertEqual(formatted(input, enabling: [rule]), expected, file: file, line: line)
		XCTAssertEqual(formatted(expected, enabling: [rule]), expected, "second pass", file: file, line: line)
		XCTAssertEqual(findings(in: expected, enabling: [rule]).map(\.message.text), [], "ordered", file: file, line: line)
	}

	// MARK: - tca-feature-layout

	func testFeatureInTheOldOrder() {
		assertOrders(TCAFeatureLayout.ruleName, """
			@Feature
			public struct SettingsFeature {
				public init() {}

				@ValueObservable
				public struct State {}

				@CasePathable
				public enum Action: Sendable {}

				@Dependency(\\.profileClient)
				private var profileClient

				public var body: some Feature {}
			}
			""", """
			@Feature
			public struct SettingsFeature {
				@Dependency(\\.profileClient)
				private var profileClient

				public init() {}

				@ValueObservable
				public struct State {}

				@CasePathable
				public enum Action: Sendable {}

				public var body: some Feature {}
			}
			""")
	}

	func testFeatureInNoOrder() {
		assertOrders(TCAFeatureLayout.ruleName, """
			@Feature
			public struct SettingsFeature {
				public var body: some Feature {}

				@Dependency(\\.profileClient)
				private var profileClient

				public enum Action: Sendable {}

				/// The user signed out; the parent closes Settings.
				private let onSignOut: () throws -> Void

				public init(onSignOut: @escaping () throws -> Void) {}

				@ValueObservable
				public struct State {}
			}
			""", """
			@Feature
			public struct SettingsFeature {
				/// The user signed out; the parent closes Settings.
				private let onSignOut: () throws -> Void

				@Dependency(\\.profileClient)
				private var profileClient

				public init(onSignOut: @escaping () throws -> Void) {}

				@ValueObservable
				public struct State {}

				public enum Action: Sendable {}

				public var body: some Feature {}
			}
			""")
	}

	func testLocalFeatureKeepsItsDomainAliasesFirst() {
		assertOrders(TCAFeatureLayout.ruleName, """
			@Feature
			internal struct SettingsLinks {
				internal typealias State = SettingsFeature.State
				internal typealias Action = SettingsFeature.Action

				internal var body: some Feature {}

				internal init() {}
			}
			""", """
			@Feature
			internal struct SettingsLinks {
				internal typealias State = SettingsFeature.State
				internal typealias Action = SettingsFeature.Action

				internal init() {}

				internal var body: some Feature {}
			}
			""")
	}

	func testHelpersAfterBodyStay() {
		let source: String = """
			@Feature
			public struct SearchFeature {
				public init() {}

				public var body: some Feature {}

				private let formatter: DateFormatter = .init()

				private func title() -> String { "" }
			}
			"""

		XCTAssertEqual(formatted(source, enabling: [TCAFeatureLayout.ruleName]), source)
	}

	// MARK: - Comments

	func testAttachedCommentsMoveAndSectionMarksStay() {
		assertOrders(TypeLayout.ruleName, """
			public struct Download {
				// MARK: - Actions

				/// Stops the transfer.
				// Keeps the partial file.
				public func cancel() {}

				// MARK: - Storage

				/// Where the file comes from.
				public var url: URL
			}
			""", """
			public struct Download {
				// MARK: - Actions

				/// Where the file comes from.
				public var url: URL

				// MARK: - Storage

				/// Stops the transfer.
				// Keeps the partial file.
				public func cancel() {}
			}
			""")
	}

	func testCommentSetOffByABlankLineStays() {
		assertOrders(TypeLayout.ruleName, """
			public struct Download {
				public func cancel() {}

				// Everything below is persisted.

				public var url: URL
			}
			""", """
			public struct Download {
				public var url: URL

				// Everything below is persisted.

				public func cancel() {}
			}
			""")
	}

	func testMarkWithoutABlankLineAfterItStaysToo() {
		assertOrders(TypeLayout.ruleName, """
			public struct Download {
				public func cancel() {}

				// MARK: - Storage
				public var url: URL
			}
			""", """
			public struct Download {
				public var url: URL

				// MARK: - Storage
				public func cancel() {}
			}
			""")
	}

	// MARK: - Blank lines

	func testGroupsAreSeparatedAndRunsKeepTheirRhythm() {
		assertOrders(TypeLayout.ruleName, """
			public struct Download {
				public func cancel() {}
				public var url: URL
				public var size: Int
				public init() {}
			}
			""", """
			public struct Download {
				public var url: URL
				public var size: Int

				public init() {}

				public func cancel() {}
			}
			""")
	}

	// MARK: - Fallbacks

	func testConditionalMembersAreOnlyReported() {
		let source: String = """
			public struct Download {
				public func cancel() {}

				#if DEBUG
					public func dump() {}
				#endif

				public var url: URL
			}
			"""

		XCTAssertEqual(formatted(source, enabling: [TypeLayout.ruleName]), source)
		XCTAssertEqual(findings(in: source, enabling: [TypeLayout.ruleName]).compactMap(\.location?.line), [8])
	}

	func testConditionalCodeInsideAMemberMovesWithIt() {
		assertOrders(TCAFeatureLayout.ruleName, """
			@Feature
			public struct SettingsFeature {
				public init() {
					#if DEBUG
						print("debug")
					#endif
				}

				@Dependency(\\.profileClient)
				private var profileClient
			}
			""", """
			@Feature
			public struct SettingsFeature {
				@Dependency(\\.profileClient)
				private var profileClient

				public init() {
					#if DEBUG
						print("debug")
					#endif
				}
			}
			""")
	}

	func testConditionalFeatureMembersAreOnlyReported() {
		let source: String = """
			@Feature
			public struct SettingsFeature {
				public init() {}

				#if DEBUG
					private let isVerbose: Bool = true
				#endif

				@Dependency(\\.profileClient)
				private var profileClient
			}
			"""

		XCTAssertEqual(formatted(source, enabling: [TCAFeatureLayout.ruleName]), source)
		XCTAssertEqual(findings(in: source, enabling: [TCAFeatureLayout.ruleName]).compactMap(\.location?.line), [10])
	}

	func testTypeLayoutLeavesFeaturesToTheirOwnRule() {
		let source: String = """
			@Feature
			public struct SearchFeature {
				public var body: some Feature {}

				private let formatter: DateFormatter = .init()
			}
			"""

		XCTAssertEqual(formatted(source, enabling: [TypeLayout.ruleName]), source)
		XCTAssertEqual(findings(in: source, enabling: [TypeLayout.ruleName]).map(\.message.text), [])
	}

	func testOrderWithinAGroupIsKept() {
		assertOrders(TypeLayout.ruleName, """
			public struct Download {
				public func cancel() {}

				public var url: URL

				public func resume() {}

				public var size: Int
			}
			""", """
			public struct Download {
				public var url: URL

				public var size: Int

				public func cancel() {}

				public func resume() {}
			}
			""")
	}

	// MARK: - autofix

	private static let unorderedClassAndStruct: String = """
		public final class Panel {
			public func open() {}

			public var isOpen: Bool = false
		}

		public struct Download {
			public func cancel() {}

			public var url: URL
		}
		"""

	func testAutofixLimitedToStructsLeavesClassesWithWarnings() {
		let adjust: (inout Configuration) -> Void = {
			$0.ruleParameters = RuleParameters(["type-layout": ["autofix": "struct,enum"]])
		}

		XCTAssertEqual(formatted(Self.unorderedClassAndStruct, enabling: [TypeLayout.ruleName], adjusting: adjust), """
			public final class Panel {
				public func open() {}

				public var isOpen: Bool = false
			}

			public struct Download {
				public var url: URL

				public func cancel() {}
			}
			""")
		XCTAssertEqual(findings(in: Self.unorderedClassAndStruct, enabling: [TypeLayout.ruleName], adjusting: adjust).count, 2)
	}

	func testAutofixExclusionStartsFromAll() {
		let adjust: (inout Configuration) -> Void = {
			$0.ruleParameters = RuleParameters(["type-layout": ["autofix": "-class"]])
		}

		XCTAssertEqual(
			formatted(Self.unorderedClassAndStruct, enabling: [TypeLayout.ruleName], adjusting: adjust),
			formatted(Self.unorderedClassAndStruct, enabling: [TypeLayout.ruleName]) { $0.ruleParameters = RuleParameters(["type-layout": ["autofix": "struct"]]) }
		)
	}

	func testAutofixOffForARegion() {
		let source: String = """
			// format:adjust type-layout autofix:false
			public struct Download {
				public func cancel() {}

				public var url: URL
			}
			"""

		XCTAssertEqual(formatted(source, enabling: [TypeLayout.ruleName]), source)
		XCTAssertEqual(findings(in: source, enabling: [TypeLayout.ruleName]).count, 1)
	}

	func testAutofixValues() {
		XCTAssertTrue(Autofix(nil, fallback: .all).includes("class"))
		XCTAssertFalse(Autofix(nil, fallback: .none).includes())
		XCTAssertFalse(Autofix("false", fallback: .all).includes("struct"))
		XCTAssertTrue(Autofix("all,-class", fallback: .none).includes("struct"))
		XCTAssertFalse(Autofix("all,-class", fallback: .none).includes("class"))
		XCTAssertTrue(Autofix("struct, enum", fallback: .none).includes("enum"))
		XCTAssertFalse(Autofix("struct, enum", fallback: .all).includes("class"))
		XCTAssertTrue(Autofix("struct", fallback: .none).includes())
	}
}
