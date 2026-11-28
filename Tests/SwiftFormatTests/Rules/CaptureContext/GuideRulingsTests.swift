//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// The guide's rulings on its own contradictions: examples from function-declarations.md,
// generic-declarations.md, attribute-own-line.md, explicit-property-type.md, ternary-nesting.md,
// explicit-access-control.md, if-multiline-conditions.md, switch-case-separation.md and the guard
// pages, and the `format:` comments that scope argument-layout's two-labeled warning.
//
//===----------------------------------------------------------------------===//

@_spi(Rules) import SwiftFormat
import SwiftParser
import SwiftSyntax
import XCTest

final class GuideRulingsTests: CaptureContextRuleTestCase {
	private func assertFixed(
		_ rules: Set<String>,
		_ input: String,
		_ expected: String,
		file: StaticString = #filePath,
		line: UInt = #line
	) {
		XCTAssertEqual(formatted(input, enabling: rules), expected, file: file, line: line)
		XCTAssertEqual(formatted(expected, enabling: rules), expected, "second pass", file: file, line: line)
	}

	private func assertUntouched(
		_ rules: Set<String>,
		_ source: String,
		file: StaticString = #filePath,
		line: UInt = #line
	) {
		XCTAssertEqual(formatted(source, enabling: rules), source, file: file, line: line)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [], file: file, line: line)
	}

	// MARK: - function-declarations

	func testTwoParametersAlwaysExpand() {
		assertFixed([FunctionDeclarations.ruleName], """
			internal init(title: String, count: Int) {
				self.title = title
			}

			internal func fetchUser(byID id: String, includingArchived: Bool) -> User {
				fatalError()
			}

			internal func merge(_ a: Int, _ bb: Int, _ c: Int, _ d: Int) {
				print(a + bb)
			}
			""", """
			internal init(
				title: String,
				count: Int
			) {
				self.title = title
			}

			internal func fetchUser(
				byID id: String,
				includingArchived: Bool
			) -> User {
				fatalError()
			}

			internal func merge(
				_ a: Int,
				_ bb: Int,
				_ c: Int,
				_ d: Int
			) {
				print(a + bb)
			}
			""")
	}

	func testShortParameterNamesStayInline() {
		assertUntouched([FunctionDeclarations.ruleName], """
			internal func sum(_ a: Int, _ b: Int) -> Int { a + b }
			internal static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
			internal func lerp(_ a: Double, _ b: Double, by t: Double) -> Double {
				a + (b - a) * t
			}
			internal func select(_ tab: Tab) {
				selection = tab
			}
			""")
	}

	func testTheShortNamesExceptionIsMeasured() {
		assertUntouched([FunctionDeclarations.ruleName], """
			internal func clamp(_ x: Int, _ lo: Int, _ hi: Int) -> Int {
				min(max(x, lo), hi)
			}
			internal func split(
				_ x: Int,
				_ lo: Int
			) -> Int {
				x
			}
			""")

		assertFixed([FunctionDeclarations.ruleName], """
			internal func move(_ tab: Tab, to window: Window) {}
			internal func mix(_ a: Int, _ b: Int, _ c: Int, _ d: Int) -> Int {}
			internal func fetch(byID id: String, in db: Database, at url: URLRequestDescription) -> Int {}
			""", """
			internal func move(
				_ tab: Tab,
				to window: Window
			) {}
			internal func mix(
				_ a: Int,
				_ b: Int,
				_ c: Int,
				_ d: Int
			) -> Int {}
			internal func fetch(
				byID id: String,
				in db: Database,
				at url: URLRequestDescription
			) -> Int {}
			""")
	}

	func testStoreHuggingExamplesStay() {
		assertUntouched([ArgumentLayout.ruleName, NestedCallHugging.ruleName, ArgumentAlignment.ruleName], """
			ExerciseList(store.scope(
				state: \\.exercises,
				action: \\.exercises
			))
			ExerciseList(
				store: store.scope(
					state: \\.exercises,
					action: \\.exercises
				),
				style: .monochrome
			)
			""")
	}

	// MARK: - generic-declarations

	func testShortPlainGenericListsStayAsWritten() {
		assertUntouched([GenericDeclarations.ruleName], """
			internal func pipe<A, B, C>(_ f: A) -> C {}
			internal func zip<Arg1, Arg2>(_ a: Arg1) {}
			internal func five<A, B, C, D, E>(_ a: A) {}
			internal func split<
				A,
				B
			>(_ a: A) {}
			internal func constrained<Upstream: Publisher, Downstream>(_ a: Upstream) {}
			""")
	}

	func testLongGenericListsGetALinePerName() {
		assertFixed([GenericDeclarations.ruleName], """
			internal func connect<Upstream, Downstream>(
				_ upstream: Upstream,
				to downstream: Downstream
			) -> Output {}
			internal final class MyComplexCustomView<ComplexCustomDelegate, ComplexCustomDataSource, Content> {}
			""", """
			internal func connect<
				Upstream,
				Downstream
			>(
				_ upstream: Upstream,
				to downstream: Downstream
			) -> Output {}
			internal final class MyComplexCustomView<
				ComplexCustomDelegate,
				ComplexCustomDataSource,
				Content
			> {}
			""")
	}

	func testGenericMeasure() {
		func measure(_ list: String) -> Int? {
			let tree: SourceFileSyntax = Parser.parse(source: "func f\(list)() {}")
			let function: FunctionDeclSyntax = tree.statements.first!.item.as(FunctionDeclSyntax.self)!
			return GenericDeclarations.measure(function.genericParameterClause!)
		}

		XCTAssertEqual(measure("<A, B, C>"), 4)
		XCTAssertEqual(measure("<Arg1, Arg2>"), 6)
		XCTAssertEqual(measure("<First, Other, Third>"), 8)
		XCTAssertEqual(measure("<Upstream, Downstream>"), 12)
		XCTAssertNil(measure("<T: Equatable>"))
	}

	// MARK: - @available

	func testAvailableAttributesAreLeftAlone() {
		let rules: Set<String> = [ArgumentLayout.ruleName, ArgumentAlignment.ruleName, NestedCallHugging.ruleName]
		assertUntouched(rules, """
			@available(macOS 15, *)
			internal func a() {}

			@available(*, deprecated, message: "This message is long enough to push the attribute past the line limit")
			internal func b() {}

			@available(
				*, deprecated,
				message: \"\"\"
				Deprecation messages are usually \\
				somewhat long
				\"\"\"
			)
			internal func c() {}
			""")
	}

	// MARK: - explicit-property-type

	func testLocalsFromLiteralsNeedATypeOthersDont() {
		let source: String = """
			internal func run(condition: Bool, view: NSView, current: Int) async throws {
				let value = condition ? 1 : 2
				let frame = view.frame
				let previous = current
				let statuses = try await Product.SubscriptionInfo.status(for: groupID)
				let retryCount = 3
				let ratio = -0.5
				let names = []
				let title = "Tabs"
				let isEnabled = true
				let counts = ["a": 1]
				let retries: Int = 3
			}
			"""

		XCTAssertEqual(lines(ExplicitPropertyType.self, in: source), [6, 7, 8, 9, 10, 11])
	}

	// MARK: - ternary-nesting

	func testThreeTernaryLevelsWarnTwoDont() {
		let source: String = """
			let icon: String = isFolder ? (isOpen ? "folder.open" : "folder") : "doc"
			let symbol: String = isFolder
			? (isShared ? (isOpen ? "folder.badge.person.crop.fill" : "folder.badge.person.crop") : (isOpen ? "folder.fill" : "folder"))
			: "doc"
			"""

		XCTAssertEqual(findings(in: source, enabling: [TernaryNesting.ruleName]).map(\.message.text), [TernaryNesting.depthSummary])
		XCTAssertEqual(lines(TernaryNesting.self, in: source), [3])
	}

	// MARK: - Confirmed behaviour

	func testAccessControlSkipsProtocolRequirementsAndTheExtensionKeyword() {
		assertFixed([ExplicitAccessControl.ruleName], """
			internal protocol Shape {
				var area: Double { get }
			}

			extension Shape {
				var name: String { "shape" }
			}
			""", """
			internal protocol Shape {
				var area: Double { get }
			}

			extension Shape {
				internal var name: String { "shape" }
			}
			""")
	}

	func testIfConditionLists() {
		let rules: Set<String> = [IfMultilineConditions.ruleName]
		let booleans: String = """
			if
				isEnabled,
				isLoaded
			{
				run()
			}
			"""
		XCTAssertEqual(formatted(booleans, enabling: rules), booleans)
		XCTAssertEqual(findings(in: booleans, enabling: rules).count, 1)

		assertUntouched(rules, """
			if
				let value,
				case .tap = event
			{
				run(value)
			}
			""")
	}

	func testExpandedSwitchOfOneCallCasesStays() {
		assertUntouched([SwitchCaseLayout.ruleName, SwitchCaseSeparation.ruleName], """
			switch action {
			case .open:
				open()

			case .close:
				close()

			case .move:
				move()
			}
			""")
	}

	func testTrivialGuardExitsKeepEitherShape() {
		let rules: Set<String> = [
			GuardTwoLine.ruleName, GuardTrivialElseBlock.ruleName, GuardComplexElseBlock.ruleName,
			GuardSplitElseBlock.ruleName, GuardConditionOnKeywordLine.ruleName,
		]
		assertUntouched(rules, """
			guard let self else { return fallback() }
			guard value > 0 else { throw Failure.negative }
			guard let self
			else { return fallback() }
			guard value > 0
			else { throw Failure.negative }
			""")

		assertFixed(rules, """
			guard value > 0 else { log(); return 0 }
			""", """
			guard value > 0 else {
				log()
				return 0
			}
			""")
	}

	// MARK: - Format comments

	private let twoLabeled: String = "\(ArgumentLayout.twoLabeledSummary)"

	private func twoLabeledLines(
		_ source: String,
		adjusting adjust: (inout Configuration) -> Void = { _ in }
	) -> [Int] {
		findings(in: source, enabling: [ArgumentLayout.ruleName], adjusting: adjust)
			.filter { $0.message.text == twoLabeled }
			.compactMap(\.location?.line)
	}

	func testTwoLabeledCallsAreNeverRewritten() {
		let source: String = """
			let font = Font.system(size: 12, weight: .bold)
			let color = NSColor(white: 0, alpha: 0.5)
			"""
		XCTAssertEqual(formatted(source, enabling: [ArgumentLayout.ruleName]), source)
		XCTAssertEqual(twoLabeledLines(source), [1, 2])
	}

	func testAdjustSetsTheParameterUntilRestore() {
		let source: String = """
			a(x: 1, y: 2)
			// format:adjust argument-layout inline-labeled-arguments:2
			b(x: 1, y: 2)
			c(x: 1, y: 2)
			// format:restore
			d(x: 1, y: 2)
			// format:adjust argument-layout inline-labeled-arguments:2
			// format:adjust argument-layout inline-labeled-arguments:1
			e(x: 1, y: 2)
			// format:restore last
			f(x: 1, y: 2)
			// format:adjust argument-layout inline-labeled-arguments:default
			g(x: 1, y: 2)
			"""
		XCTAssertEqual(twoLabeledLines(source), [1, 6, 9, 13])
	}

	func testRestoreByNameUndoesEveryAdjustment() {
		let source: String = """
			// format:adjust argument-layout inline-labeled-arguments:2
			// format:stash trailing-operator
			// format:adjust argument-layout inline-labeled-arguments:2
			a(x: 1, y: 2)
			// format:restore argument-layout
			b(x: 1, y: 2)
			"""
		XCTAssertEqual(twoLabeledLines(source), [6])
	}

	func testScopedAdjustAndCounts() {
		let source: String = """
			// format:adjust:next:2 argument-layout inline-labeled-arguments:2
			a(x: 1, y: 2)
			b(x: 1, y: 2)
			c(x: 1, y: 2)
			// format:disable:next:2 argument-layout
			d(x: 1, y: 2)
			e(x: 1, y: 2)
			f(x: 1, y: 2)
			g(x: 1, y: 2)
			h(x: 1, y: 2)
			// format:disable:previous:2 argument-layout
			i(x: 1, y: 2) // format:adjust:this argument-layout inline-labeled-arguments:2
			"""
		XCTAssertEqual(twoLabeledLines(source), [4, 8])
	}

	func testScopedStashAndRestore() {
		let source: String = """
			// format:stash argument-layout
			a(x: 1, y: 2)
			// format:restore:next
			b(x: 1, y: 2)
			c(x: 1, y: 2)
			// format:restore last
			d(x: 1, y: 2)
			// format:stash:next:2
			e(x: 1, y: 2)
			f(x: 1, y: 2)
			g(x: 1, y: 2)
			"""
		XCTAssertEqual(twoLabeledLines(source), [4, 7, 11])
	}

	func testTheConfigurationSetsTheParameter() {
		let source: String = """
			a(x: 1, y: 2)
			// format:adjust argument-layout inline-labeled-arguments:1
			b(x: 1, y: 2)
			// format:adjust argument-layout inline-labeled-arguments:default
			c(x: 1, y: 2)
			"""
		XCTAssertEqual(twoLabeledLines(source) { $0.ruleParameters = .init(["argument-layout": ["inline-labeled-arguments": "2"]]) }, [3])
	}

	func testRuleParametersDecodeScalars() throws {
		let json: String = #"{ "ruleParameters": { "argument-layout": { "inline-labeled-arguments": 2 }, "other": { "on": true, "name": "x" } } }"#
		let configuration: Configuration = try JSONDecoder().decode(Configuration.self, from: Data(json.utf8))
		XCTAssertEqual(configuration.ruleParameters["argument-layout", "inline-labeled-arguments"], "2")
		XCTAssertEqual(configuration.ruleParameters["other", "on"], "true")
		XCTAssertEqual(configuration.ruleParameters["other", "name"], "x")
	}
}
