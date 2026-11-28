//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// The measured argument and parameter layout, with the reference examples it was specified with
// and the examples of argument-alignment.md, function-declarations.md and nested-call-hugging.md.
//
//===----------------------------------------------------------------------===//

@_spi(Rules) import SwiftFormat
import XCTest
import _SwiftFormatTestSupport

final class ArgumentLayoutTests: CaptureContextRuleTestCase {
	private let rules: Set<String> = [
		ArgumentAlignment.ruleName,
		ArgumentLayout.ruleName,
		FunctionDeclarations.ruleName,
	]

	private func assertLayout(
		_ input: String,
		_ expected: String,
		file: StaticString = #filePath,
		line: UInt = #line
	) {
		XCTAssertEqual(formatted(input, enabling: rules), expected, file: file, line: line)
		XCTAssertEqual(formatted(expected, enabling: rules), expected, "second pass", file: file, line: line)
		XCTAssertEqual(findings(in: expected, enabling: rules).map(\.message.text), [], file: file, line: line)
	}

	private func assertUnchanged(
		_ source: String,
		file: StaticString = #filePath,
		line: UInt = #line
	) {
		assertLayout(source, source, file: file, line: line)
	}

	// MARK: - Calls

	func testShortAndLightCallsStay() {
		assertUnchanged("""
			someFunctionCall(0)
			someFunctionCall(argument: 0)
			someFunctionCall(
				argument: 0
			)
			sum(0, 1)
			someFunctionCall(0, arg2: 0) {}
			print(sum(2, 2))
			super.viewDidAppear(animated)
			run(after: 2, perform: {
				work()
			})
			""")
	}

	/// Two labeled arguments on one line are the author's to judge: reported, never moved.
	func testTwoLabeledArgumentsAreReportedNotMoved() {
		let sources: [String] = [
			"someFunctionCall(arg1: 0, arg2: 0)",
			"let user: User = fetchUser(byID: id, includingArchived: true)",
		]

		for source in sources {
			XCTAssertEqual(formatted(source, enabling: rules), source)
			XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [ArgumentLayout.twoLabeledSummary])
		}

		// Broken by hand, the call is left alone too.
		assertUnchanged("""
			let user: User = fetchUser(
				byID: id,
				includingArchived: true
			)
			""")
	}

	func testAFormatCommentSilencesTwoLabeledArguments() {
		assertUnchanged("""
			// format:disable:next argument-layout
			let user: User = fetchUser(byID: id, includingArchived: true)
			""")
	}

	/// Past its line limit, a call with two labeled arguments still breaks.
	func testTwoLabeledArgumentsPastTheLimitBreak() {
		assertLayout("""
			let user: User = fetchUser(byIdentifierFromTheAccountsDirectory: id, includingArchivedAccounts: true)
			""", """
			let user: User = fetchUser(
				byIdentifierFromTheAccountsDirectory: id,
				includingArchivedAccounts: true
			)
			""")
	}

	func testThreeArgumentsWithALabelBreak() {
		assertLayout("let manager: SessionManager = .init(configuration: configuration, delegate: delegate, queue: queue)", """
			let manager: SessionManager = .init(
				configuration: configuration,
				delegate: delegate,
				queue: queue
			)
			""")
	}

	/// Ten or more arguments get half the limit: 40 characters. A trailing closure isn't counted or
	/// measured, and a closure on the call's line is measured on its own.
	func testTheLimitShrinksWithTheArgumentCount() {
		assertUnchanged("sum(0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10) { result in print($0) }")

		assertLayout("sum(0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12) { result in print($0) }", """
			sum(
				0,
				1,
				2,
				3,
				4,
				5,
				6,
				7,
				8,
				9,
				10,
				11,
				12
			) { result in print($0) }
			""")
	}

	func testAConfiguredLimit() {
		var configuration: Configuration = Self.configuration(enabling: [ArgumentLayout.ruleName])
		configuration.preferredLineLimit = .init(local: 20)
		var output: String = ""
		try! SwiftFormatter(configuration: configuration).format(
			source: "sum(firsts, second)",
			assumingFileURL: nil,
			selection: .infinite,
			to: &output
		)

		// 19 characters, two arguments: past the limit of 20 × 0.94 = 18.9.
		XCTAssertEqual(output, "sum(\n\tfirsts,\n\tsecond\n)")
	}

	func testAMultilineArgumentFollowedByOthers() {
		assertLayout("""
			let offSites: [Profile.ID: [String]] = .init(profiles.compactMap { profile in
				profile.darkPagesOffSites.map { (profile.id, $0) }
			}, uniquingKeysWith: { first, _ in first })
			""", """
			let offSites: [Profile.ID: [String]] = .init(
				profiles.compactMap { profile in
					profile.darkPagesOffSites.map { (profile.id, $0) }
				},
				uniquingKeysWith: { first, _ in first }
			)
			""")
	}

	func testTheObjectiveCShapeBreaks() {
		assertLayout("""
			someFunction(arg1: 0,
			             arg2: 1)
			""", """
			someFunction(
				arg1: 0,
				arg2: 1
			)
			""")
	}

	// MARK: - Hugging

	func testALoneCallThatBreaksIsHugged() {
		assertLayout("""
			someFunctionCall(anotherCall(arg1: "first-argument", arg2: "second-argument", arg3: 3))
			""", """
			someFunctionCall(anotherCall(
				arg1: "first-argument",
				arg2: "second-argument",
				arg3: 3
			))
			""")

		assertLayout("""
			.sheet(item: $store.scope(state: \\.settings, action: \\.settings, animation: .default)) { settingsStore in
				SettingsView(settingsStore)
			}
			""", """
			.sheet(item: $store.scope(
				state: \\.settings,
				action: \\.settings,
				animation: .default
			)) { settingsStore in
				SettingsView(settingsStore)
			}
			""")
	}

	func testAThirdCallOnTheLineBreaks() {
		assertLayout("""
			await send(.event(.loginResponse(arg1: "first-argument", arg2: "second-argument", arg3: 3)))
			""", """
			await send(
				.event(.loginResponse(
					arg1: "first-argument",
					arg2: "second-argument",
					arg3: 3
				))
			)
			""")
	}

	func testOtherArgumentsWrapEveryCallOnItsOwn() {
		assertLayout("""
			ExerciseRow(store: rowStore.scope(state: \\.row, action: \\.row, animation: .default), isCompact: true)
			""", """
			ExerciseRow(
				store: rowStore.scope(
					state: \\.row,
					action: \\.row,
					animation: .default
				),
				isCompact: true
			)
			""")
	}

	/// From arx-browser: the inner call breaks, so the outer one, which has another argument,
	/// breaks in the same pass rather than on the next one.
	func testABreakingCallAmongOtherArgumentsBreaksItsList() {
		assertLayout("""
			expectNoDifference(try space(work, current: mail, recent: [code]), mail)
			""", """
			expectNoDifference(
				try space(
					work,
					current: mail,
					recent: [code]
				),
				mail
			)
			""")
	}

	/// A closure written after a breaking lone call is another argument: no hug.
	func testAClosureArgumentAfterABreakingCallBreaksTheList() {
		assertLayout("""
			organization = try organization.applying(.setSpaceAppearance(id: space.id, tint: 10, isPinned: true), uuid: { UUID() })
			""", """
			organization = try organization.applying(
				.setSpaceAppearance(
					id: space.id,
					tint: 10,
					isPinned: true
				),
				uuid: { UUID() }
			)
			""")
	}

	/// From arx-browser: a call in a string interpolation is left alone.
	func testCallsInStringInterpolationsStay() {
		assertUnchanged(#"""
			let script: String = """
				const offset = \(max(0, offset), clamped: true, to: limit);
				"""
			"""#)
	}

	/// Macro arguments are laid out like call arguments, and length breaks the outermost list
	/// first: `encode(…)` fits on the line it moves to.
	func testMacrosAndOutsideInBreaks() {
		XCTAssertEqual(
			formatted("""
				#expect((try? JSONDecoder().decode(Client.Capabilities.self, from: JSONEncoder().encode(parameters["capabilities"]))) != nil)
				""", enabling: rules.union([OperatorLayout.ruleName])),
			"""
			#expect(
				(try? JSONDecoder().decode(
					Client.Capabilities.self,
					from: JSONEncoder().encode(parameters["capabilities"])
				))
				!= nil
			)
			"""
		)
	}

	/// A call is measured from its name: a short call at the end of a long line stays whole.
	func testAShortCallAtTheEndOfALongLineStays() {
		assertUnchanged("""
			let snapshot = Snapshot(
				unpinnedTabs: Array(ids[4...]).enumerated().filter { !$0.offset.isMultiple(of: 2) }.map(\\.element)
			)
			""")
	}

	func testTheWrappedShapeIsAWarning() {
		let source: String = """
			someFunctionCall(
				anotherCall(
					arg1: "first-argument",
					arg2: "second-argument"
				)
			)
			"""

		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(lines(NestedCallHugging.self, in: source), [1])
		XCTAssertEqual(lines(NestedCallHugging.self, in: """
			someFunctionCall(anotherCall(
				arg1: "first-argument",
				arg2: "second-argument"
			))
			"""), [])
	}

	// MARK: - Parameters

	func testParameters() {
		assertUnchanged("""
			internal func select(_ tab: Tab) {
				selection = tab.id
			}

			internal func sum(_ a: Int, _ b: Int) -> Int { a + b }
			""")

		assertLayout("""
			internal func sendRequest(_ request: URLRequest, using session: URLSession) async throws -> (Data, Response) {
				try await session.data(for: request)
			}
			""", """
			internal func sendRequest(
				_ request: URLRequest,
				using session: URLSession
			) async throws -> (Data, Response) {
				try await session.data(for: request)
			}
			""")

		assertLayout("""
			internal init(profile: Profile, space: Space) {}
			""", """
			internal init(
				profile: Profile,
				space: Space
			) {}
			""")

		assertLayout("""
			internal func move(_ tab: Tab, _ space: Space, _ index: Int) {}
			""", """
			internal func move(
				_ tab: Tab,
				_ space: Space,
				_ index: Int
			) {}
			""")
	}

	func testParametersAlignedUnderTheFirst() {
		assertLayout("""
			internal init(profile: Profile,
			              space: Space,
			              isPinned: Bool) {
				self.profile = profile
			}
			""", """
			internal init(
				profile: Profile,
				space: Space,
				isPinned: Bool
			) {
				self.profile = profile
			}
			""")
	}

	// MARK: - Findings

	func testFindings() {
		var configuration: Configuration = .forTesting(enabledRule: ArgumentLayout.ruleName)
		configuration.indentation = .tabs(1)
		assertFormatting(
			ArgumentLayout.self,
			input: "someFunctionCall1️⃣(arg1: 0, arg2: 0, arg3: 0)\nsomeFunctionCall2️⃣(arg1: 0, arg2: 0)",
			expected: "someFunctionCall(\n\targ1: 0,\n\targ2: 0,\n\targ3: 0\n)\nsomeFunctionCall(arg1: 0, arg2: 0)",
			findings: [
				FindingSpec("1️⃣", message: ArgumentLayout.summary),
				FindingSpec("2️⃣", message: ArgumentLayout.twoLabeledSummary),
			],
			configuration: configuration
		)
	}
}
