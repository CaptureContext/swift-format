//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// The fixes that write code: explicit-property-type, struct-initializers, explicit-self,
// weak-captures and function-references, and their `autofix` scopes.
//
//===----------------------------------------------------------------------===//

@_spi(Rules) import SwiftFormat
import XCTest

final class CodeAutofixTests: CaptureContextRuleTestCase {
	private func autofix(_ rule: String, _ value: String) -> (inout Configuration) -> Void {
		{ $0.ruleParameters = RuleParameters([rule: ["autofix": value]]) }
	}

	private func assertFixes(
		_ rule: String,
		_ input: String,
		_ expected: String,
		adjusting adjust: @escaping (inout Configuration) -> Void = { _ in },
		file: StaticString = #filePath,
		line: UInt = #line
	) {
		XCTAssertEqual(formatted(input, enabling: [rule], adjusting: adjust), expected, file: file, line: line)
		XCTAssertEqual(formatted(expected, enabling: [rule], adjusting: adjust), expected, "second pass", file: file, line: line)
	}

	// MARK: - explicit-property-type

	func testLiteralsGetTheirDefaultType() {
		assertFixes(ExplicitPropertyType.ruleName, """
			struct Panel {
				private var canGoForward = false
				let ratios = [1, 2.5]
				let view = makeView()
			}

			func run() {
				let retryCount = 3
				var name = "x\\(retryCount)"
				let map = ["a": [1], "b": [2]]
				let offset = -4
				let empty = []
				let pattern = /a+/
				let mixed = [1, "a"]
				let a = 1, b = true
			}
			""", """
			struct Panel {
				private var canGoForward: Bool = false
				let ratios: [Double] = [1, 2.5]
				let view = makeView()
			}

			func run() {
				let retryCount: Int = 3
				var name: String = "x\\(retryCount)"
				let map: [String: [Int]] = ["a": [1], "b": [2]]
				let offset: Int = -4
				let empty = []
				let pattern = /a+/
				let mixed = [1, "a"]
				let a: Int = 1, b: Bool = true
			}
			""")
	}

	func testLiteralFixesByScope() {
		let source: String = """
			struct Panel {
				var isOpen = false

				func run() {
					let count = 3
				}
			}
			"""

		XCTAssertEqual(formatted(source, enabling: [ExplicitPropertyType.ruleName], adjusting: autofix(ExplicitPropertyType.ruleName, "locals")), """
			struct Panel {
				var isOpen = false

				func run() {
					let count: Int = 3
				}
			}
			""")
		XCTAssertEqual(findings(in: source, enabling: [ExplicitPropertyType.ruleName]).count, 2)
	}

	// MARK: - struct-initializers

	func testMemberwiseInitializerIsWrittenOut() {
		assertFixes(StructInitializers.ruleName, """
			public struct Profile {
				public var name: String = ""
				public var age = 3
				public let id: UUID
				public let kind: String = "user"
				public var note: String?
				public var onChange: @Sendable (Int) -> Void
				public var count: Int = 0 {
					didSet { print(count) }
				}

				public func greet() {}
			}

			struct Hidden {
				private var secret: String
				var shown: Int
			}
			""", """
			public struct Profile {
				public var name: String
				public var age: Int
				public let id: UUID
				public let kind: String = "user"
				public var note: String?
				public var onChange: @Sendable (Int) -> Void
				public var count: Int {
					didSet { print(count) }
				}

				internal init(
					name: String = "",
					age: Int = 3,
					id: UUID,
					note: String? = nil,
					onChange: @escaping @Sendable (Int) -> Void,
					count: Int = 0
				) {
					self.name = name
					self.age = age
					self.id = id
					self.note = note
					self.onChange = onChange
					self.count = count
				}

				public func greet() {}
			}

			struct Hidden {
				private var secret: String
				var shown: Int

				private init(
					secret: String,
					shown: Int
				) {
					self.secret = secret
					self.shown = shown
				}
			}
			""")
	}

	func testMemberwiseThatCantBeMatchedStaysAWarning() {
		let source: String = """
			struct Wrapped {
				@State var value: Int
			}

			struct Lazy {
				var value: Int
				lazy var cache: [Int] = []
			}

			struct Untyped {
				var value = makeValue()
			}
			"""

		XCTAssertEqual(formatted(source, enabling: [StructInitializers.ruleName]), source)
		XCTAssertFalse(findings(in: source, enabling: [StructInitializers.ruleName]).isEmpty)
	}

	func testMemberwiseScopeOff() {
		let source: String = """
			struct Single {
				var value: Int
			}
			"""

		XCTAssertEqual(formatted(source, enabling: [StructInitializers.ruleName], adjusting: autofix(StructInitializers.ruleName, "-memberwise")), source)
	}

	// MARK: - explicit-self

	func testOwnPropertiesAreQualifiedNextToSuper() {
		assertFixes(ExplicitSelf.ruleName, """
			final class Panel: NSView {
				var title: String = ""

				override func layout() {
					super.layout()
					title = "Panel"
					backgroundColor = .clear
				}
			}

			extension Panel {
				override func viewDidMoveToWindow() {
					super.viewDidMoveToWindow()
					title = "Moved"
				}
			}
			""", """
			final class Panel: NSView {
				var title: String = ""

				override func layout() {
					super.layout()
					self.title = "Panel"
					backgroundColor = .clear
				}
			}

			extension Panel {
				override func viewDidMoveToWindow() {
					super.viewDidMoveToWindow()
					self.title = "Moved"
				}
			}
			""")
	}

	// MARK: - weak-captures

	func testWeakSelfIsUnwrappedOnce() {
		assertFixes(WeakCaptures.ruleName, """
			func load() {
				request.onComplete { [weak self] response in
					self?.updateModel(response)
					self?.state.value = response.value
				}
			}
			""", """
			func load() {
				request.onComplete { [weak self] response in
					guard let self else { return }
					self.updateModel(response)
					self.state.value = response.value
				}
			}
			""")
	}

	func testWeakSelfStaysWhenUnwrappingChangesSomething() {
		let source: String = """
			func load() {
				request.onComplete { [weak self] response in
					log(response)
					self?.updateModel(response)
					self?.render()
				}
				request.onFailure { [weak self] error in
					self?.show(error)
					self?.schedule { self?.retry() }
				}
			}
			"""

		XCTAssertEqual(formatted(source, enabling: [WeakCaptures.ruleName]), source)
		XCTAssertEqual(findings(in: source, enabling: [WeakCaptures.ruleName]).count, 2)
	}

	// MARK: - function-references

	func testNullaryClosuresBecomeReferencesWhenOptedIn() {
		let source: String = """
			Scope(\\.toolbar, child: { ToolbarFeature() })
			Scope(\\.search) { SearchFeature() }
			items.map { Item($0) }
			"""

		XCTAssertEqual(formatted(source, enabling: [FunctionReferences.ruleName]), source)
		assertFixes(FunctionReferences.ruleName, source, """
			Scope(\\.toolbar, child: ToolbarFeature.init)
			Scope(\\.search) { SearchFeature() }
			items.map { Item($0) }
			""", adjusting: autofix(FunctionReferences.ruleName, "nullary"))
	}

	// MARK: - Found in arx

	func testSelfStaysOnAMemberNamedWithAKeyword() {
		let source: String = """
			struct Row {
				var `extension`: Extension

				var id: String {
					self.extension.id + self.name
				}
			}
			"""

		XCTAssertEqual(formatted(source, enabling: [ExplicitSelf.ruleName]), """
			struct Row {
				var `extension`: Extension

				var id: String {
					self.extension.id + name
				}
			}
			""")
	}

	func testClosureInACatchClauseStaysInParentheses() {
		let source: String = """
			do {
				try run()
			} catch Failure.unavailable where delays.first.map({ $0 < limit }) == true {
				retry()
			}
			"""

		XCTAssertEqual(formatted(source, enabling: [TrailingClosures.ruleName]), source)
	}

	func testLabeledOneLineClosuresStayInAWrappedCall() {
		let source: String = """
			let percent: Conversion = .inline(
				extract: { $0 * 100 },
				embed: { $0 / 100 }
			)
			"""

		XCTAssertEqual(formatted(source, enabling: [TrailingClosures.ruleName]), source)
		XCTAssertEqual(findings(in: source, enabling: [TrailingClosures.ruleName]).map(\.message.text), [])
	}

	func testACallbackNamedAfterItsEventKeepsItsLabel() {
		let source: String = """
			Scope(\\.about) {
				About(onOpenAcknowledgment: { url in
					try store.send(.openTab(url))
				})
			}
			"""

		XCTAssertEqual(formatted(source, enabling: [TrailingClosures.ruleName]), source)
		XCTAssertEqual(findings(in: source, enabling: [TrailingClosures.ruleName]).map(\.message.text), [])
		XCTAssertFalse(findings(in: "run(once: {\n\twork()\n})", enabling: [TrailingClosures.ruleName]).isEmpty)
	}

	func testAddedSelfIsLaidOutInTheSamePass() {
		let source: String = """
			final class Tests: XCTestCase {
				var permissions: Permissions

				override func setUp() {
					super.setUp()
					permissions = WebKitSitePermissions(read: { _ in nil }, write: { _, _ in nil })
				}
			}
			"""

		let once: String = formatted(source, enabling: Self.captureContextRuleNames)
		XCTAssertEqual(formatted(once, enabling: Self.captureContextRuleNames), once)
		XCTAssertTrue(once.contains("self.permissions = "))
	}
}
