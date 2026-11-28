//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// The fixes that complete partly automated guide rules, with the guide pages' examples:
// comments.md, switch-case-layout.md, nested-call-hugging.md, read-only-properties.md,
// type-sugar.md and tab-indentation.md.
//
//===----------------------------------------------------------------------===//

@_spi(Rules) import SwiftFormat
import XCTest
import _SwiftFormatTestSupport

final class GuideAutofixTests: CaptureContextRuleTestCase {
	/// Formats `input` to `expected` with only `rules`, then checks that `expected` stays and
	/// reports nothing.
	private func assertFixed(
		_ rules: Set<String>,
		_ input: String,
		_ expected: String,
		file: StaticString = #filePath,
		line: UInt = #line
	) {
		XCTAssertEqual(formatted(input, enabling: rules), expected, file: file, line: line)
		XCTAssertEqual(formatted(expected, enabling: rules), expected, "second pass", file: file, line: line)
		XCTAssertEqual(findings(in: expected, enabling: rules).map(\.message.text), [], file: file, line: line)
	}

	/// Checks that `rules` leave `source` as written but report `messages`.
	private func assertReportedOnly(
		_ rules: Set<String>,
		_ source: String,
		_ messages: [String],
		file: StaticString = #filePath,
		line: UInt = #line
	) {
		XCTAssertEqual(formatted(source, enabling: rules), source, file: file, line: line)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), messages, file: file, line: line)
	}

	// MARK: - comments

	private var comments: Set<String> { [NoBlockComments.ruleName] }
	private let blockComment: String = "replace this block comment with line comments"

	func testABlockCommentThatRestatesTheCode() {
		assertFixed(comments, """
			/* increment the retry count */
			retryCount += 1
			""", """
			// increment the retry count
			retryCount += 1
			""")
	}

	func testABlockCommentOverSeveralLines() {
		assertFixed(comments, """
			func retry() async throws {
				/*
				 The first retry often races the server's own restart,
				 so wait a moment before trying again.
				 */
				try await Task.sleep(for: .milliseconds(200))
			}
			""", """
			func retry() async throws {
				// The first retry often races the server's own restart,
				// so wait a moment before trying again.
				try await Task.sleep(for: .milliseconds(200))
			}
			""")
	}

	func testAStarredBlockCommentWithABlankLine() {
		assertFixed(comments, """
			/* Retries the request.
			 *
			 * Waits between attempts.
			 */
			retry()
			""", """
			// Retries the request.
			//
			// Waits between attempts.
			retry()
			""")
	}

	func testABlockCommentInsideALineEndingIt() {
		assertFixed(comments, """
			let timeout: Duration = .seconds(30) /* the server's own limit */
			""", """
			let timeout: Duration = .seconds(30) // the server's own limit
			""")
	}

	func testABlockCommentWithCodeAfterItIsReportedOnly() {
		assertReportedOnly(comments, "let total: Int = base /* before tax */ + tax", [blockComment])
	}

	// MARK: - switch-case-layout

	private var switches: Set<String> { [SwitchCaseLayout.ruleName, SwitchCaseSeparation.ruleName] }

	func testASimpleMappingSpreadOverLinesIsCompacted() {
		assertFixed(switches, """
			switch self {
			case .normal:
				.normal
			case .custom:
				.custom
			}
			""", """
			switch self {
			case .normal: .normal
			case .custom: .custom
			}
			""")
	}

	func testReturnedValuesAndLiteralsAreAMapping() {
		assertFixed(switches, """
			switch mode {
			case .light:
				return 0
			case .dark:
				return 1
			default:
				return nil
			}
			""", """
			switch mode {
			case .light: return 0
			case .dark: return 1
			default: return nil
			}
			""")
	}

	func testCallsOnTheNextLineStayMedium() {
		let source: String = """
			switch action {
			case .open:
				openWindow()
			case .close:
				closeWindow()
			}
			"""
		XCTAssertEqual(formatted(source, enabling: switches), source)
	}

	func testAnExpandedMappingStaysExpanded() {
		let source: String = """
			switch self {
			case .normal:
				.normal

			case .custom:
				.custom
			}
			"""
		XCTAssertEqual(formatted(source, enabling: switches), source)
	}

	// MARK: - nested-call-hugging

	private var hugging: Set<String> { [NestedCallHugging.ruleName] }

	func testALevelThatHoldsOneCallIsHugged() {
		assertFixed(hugging, """
			SomeView(
				Store(
					initialState: SomeFeature.State(),
					reducer: SomeFeature.init
				)
			)
			""", """
			SomeView(Store(
				initialState: SomeFeature.State(),
				reducer: SomeFeature.init
			))
			""")
	}

	func testEveryNestedCallALevelDeeperHugsTheInnermostPair() {
		assertFixed(hugging, """
			func login() async {
				await send(
					.event(
						.loginResponse(
							Result {
								try await apiClient.login()
							}
						)
					)
				)
			}
			""", """
			func login() async {
				await send(
					.event(.loginResponse(
						Result {
							try await apiClient.login()
						}
					))
				)
			}
			""")
	}

	func testThreeCallsHuggedOnOneLineAreReported() {
		assertReportedOnly(hugging, """
			await send(.event(.loginResponse(
				Result { try await apiClient.login() }
			)))
			""", [NestedCallHugging.threeCallsSummary])
	}

	func testThePreferredHugsStay() {
		for source in [
			"""
			SomeView(Store(
				initialState: SomeFeature.State(),
				reducer: SomeFeature.init
			))
			""",
			"""
			await send(
				.event(.loginResponse(
					Result { try await apiClient.login() }
				))
			)
			""",
			"""
			.sheet(item: $store.scope(
				state: \\.settings,
				action: \\.settings
			)) { settingsStore in
				SettingsView(settingsStore)
			}
			""",
			"""
			ExerciseRow(
				store: rowStore.scope(
					state: \\.row,
					action: \\.row
				),
				isCompact: true
			)
			""",
		] {
			assertReportedOnly(hugging, source, [])
		}
	}

	// MARK: - read-only-properties

	private var getters: Set<String> { [UseSingleLinePropertyGetter.ruleName] }

	func testAGetBlockAroundOneExpression() {
		assertFixed(getters, """
			internal var diameter: Double {
				get {
					radius * 2
				}
			}
			""", "internal var diameter: Double { radius * 2 }")
	}

	func testAGetBlockOnOneLine() {
		assertFixed(getters, "internal var isEmpty: Bool { get { items.isEmpty } }", "internal var isEmpty: Bool { items.isEmpty }")
	}

	func testAGetBlockAroundSeveralStatements() {
		assertFixed(getters, """
			internal struct Cart {
				internal var summary: String {
					get {
						let count: Int = items.count
						return "\\(count) items"
					}
				}
			}
			""", """
			internal struct Cart {
				internal var summary: String {
					let count: Int = items.count
					return "\\(count) items"
				}
			}
			""")
	}

	func testAGetBlockInASubscript() {
		assertFixed(getters, """
			internal subscript(index: Int) -> Tab {
				get {
					tabs[index]
				}
			}
			""", "internal subscript(index: Int) -> Tab { tabs[index] }")
	}

	func testAGetterPastTheLineStaysExpanded() {
		assertFixed(getters, """
			internal var isReadyToSubmit: Bool {
				get {
					isValid && !isSubmitting && attachments.allSatisfy(\\.isUploaded) && !isOffline
				}
			}
			""", """
			internal var isReadyToSubmit: Bool {
				isValid && !isSubmitting && attachments.allSatisfy(\\.isUploaded) && !isOffline
			}
			""")
	}

	func testAGetterWithASetterStays() {
		assertReportedOnly(getters, """
			internal var name: String {
				get { storage.name }
				set { storage.name = newValue }
			}
			""", [])
	}

	// MARK: - type-sugar

	func testAnUninitializedOptionalVarIsReportedOnly() {
		assertReportedOnly([UseShorthandTypeNames.ruleName], "internal var selectedTab: Optional<Tab>", [
			"use shorthand syntax for this 'Optional' type by hand: `T?` adds an implicit `= nil`, so check the initializers first",
		])
	}

	// MARK: - tab-indentation

	private var tabs: Set<String> { [TabIndentation.ruleName] }

	func testSpacesForEachLevelBecomeTabs() {
		assertFixed(tabs, """
			internal func process(_ values: [Int]) -> [Int] {
			    values.map { value in
			        // Doubled for the preview.
			        value * 2
			    }
			}
			""", """
			internal func process(_ values: [Int]) -> [Int] {
				values.map { value in
					// Doubled for the preview.
					value * 2
				}
			}
			""")
	}

	func testTwoSpaceLevelsBecomeTabs() {
		assertFixed(tabs, "if ready {\n  start()\n}", "if ready {\n\tstart()\n}")
	}

	func testSpacesUsedToAlignAreReportedOnly() {
		let summary: String = TabIndentation.summary
		assertReportedOnly(tabs, """
			let manager: SessionManager = .init(configuration: configuration,
			                                    delegate: delegate)
			""", [summary])
		assertReportedOnly(tabs, """
			if let source = CGImageSourceCreateWithData(data as CFData, nil),
			   let identifier = CGImageSourceGetType(source) as String? {
				return identifier
			}
			""", [summary])
	}

	func testAFileWithAMultilineStringIsReportedOnly() {
		assertReportedOnly(tabs, "func text() -> String {\n    \"\"\"\n    body\n    \"\"\"\n}", [
			TabIndentation.summary,
			TabIndentation.summary,
		])
	}
}
