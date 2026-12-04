//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// Examples from trailing-closures.md, and argument-alignment.md's `uniquingKeysWith:`.
//
//===----------------------------------------------------------------------===//

@_spi(Rules) import SwiftFormat
import XCTest

final class TrailingClosuresTests: CaptureContextRuleTestCase {
	/// trailing-closures with the layout rules it runs before.
	private let rules: Set<String> = [
		TrailingClosures.ruleName, ArgumentLayout.ruleName, NestedCallHugging.ruleName,
		ArgumentAlignment.ruleName, ClosureLayout.ruleName,
	]

	private func movingLabeled(_ configuration: inout Configuration) {
		configuration.ruleParameters = .init(["trailing-closures": ["move-labeled-closures": "true"]])
	}

	private func assertFixed(
		_ input: String,
		_ expected: String,
		movingLabeled: Bool = false,
		file: StaticString = #filePath,
		line: UInt = #line
	) {
		let adjust: (inout Configuration) -> Void = movingLabeled ? self.movingLabeled : { _ in }
		XCTAssertEqual(formatted(input, enabling: rules, adjusting: adjust), expected, file: file, line: line)
		XCTAssertEqual(formatted(expected, enabling: rules, adjusting: adjust), expected, "second pass", file: file, line: line)
	}

	private func messages(
		_ source: String,
		movingLabeled: Bool = false
	) -> [String] {
		let adjust: (inout Configuration) -> Void = movingLabeled ? self.movingLabeled : { _ in }
		return findings(in: source, enabling: [TrailingClosures.ruleName], adjusting: adjust).map(\.message.text)
	}

	// MARK: - Avoid

	func testLastLabeledClosureTrailsWithTheParameter() {
		let input: String = """
			run(after: 2, perform: {
				work()
			})
			"""
		assertFixed(input, """
			run(after: 2) {
				work()
			}
			""", movingLabeled: true)

		// By default a labeled closure is reported and left in place.
		assertFixed(input, input)
		XCTAssertEqual(messages(input), [TrailingClosures.labeledSummary])
	}

	func testTwoClosuresBothTrail() {
		let input: String = """
			withAnimation(duration: .seconds(1), body: {
				text = "\\(count + 1)"
			}, completion: {
				print("animation finished")
			})
			"""
		assertFixed(input, """
			withAnimation(duration: .seconds(1)) {
				text = "\\(count + 1)"
			} completion: {
				print("animation finished")
			}
			""", movingLabeled: true)

		// argument-layout no longer breaks the closures into labeled arguments.
		assertFixed(input, input)
	}

	func testOnlyTheLastOfTwoTrailingIsReported() {
		let input: String = """
			withAnimation(duration: .seconds(1), body: {
				text = "\\(count + 1)"
			}) {
				print("animation finished")
			}
			"""
		assertFixed(input, input, movingLabeled: true)
		XCTAssertEqual(messages(input, movingLabeled: true), [TrailingClosures.mixedSummary])
	}

	func testATrailingClosureInAConditionIsReported() {
		let input: String = """
			if items.contains { $0.isPinned } {
				showPinnedSection()
			}
			"""
		XCTAssertEqual(formatted(input, enabling: rules), input)
		XCTAssertEqual(messages(input), [TrailingClosures.conditionSummary])
	}

	// MARK: - Prefer

	func testPreferredFormsStay() {
		let sources: [String] = [
			"""
			run(after: 2) {
				work()
			}
			""",
			"""
			let titles: [String] = tabs.map { $0.title }
			""",
			"""
			withAnimation(duration: .seconds(1)) {
				text = "\\(count + 1)"
			} completion: {
				print("animation finished")
			}
			""",
			"""
			if items.contains(where: { $0.isPinned }) {
				showPinnedSection()
			}
			""",
			"""
			let offSites: [Profile.ID: [String]] = .init(
				profiles.compactMap { profile in
					profile.darkPagesOffSites.map { (profile.id, $0) }
				},
				uniquingKeysWith: { first, _ in first }
			)
			""",
		]

		for source in sources {
			assertFixed(source, source, movingLabeled: true)
			XCTAssertEqual(messages(source, movingLabeled: true), [], source)
		}
	}

	// MARK: - More cases

	func testAnUnlabeledClosureMovesAndEmptyParenthesesGo() {
		assertFixed("""
			let titles: [String] = tabs.map({ $0.title })
			let values: [Int] = outer(inner(1, { $0 + 1 }), 2)
			queue.async(execute: {
				work()
			})
			""", """
			let titles: [String] = tabs.map { $0.title }
			let values: [Int] = outer(inner(1) { $0 + 1 }, 2)
			queue.async(execute: {
				work()
			})
			""")

		assertFixed("""
			queue.async(execute: {
				work()
			})
			""", """
			queue.async {
				work()
			}
			""", movingLabeled: true)
	}

	func testClosuresStayInStatementHeaders() {
		let source: String = """
			guard let tab = tabs.first(where: { $0.isPinned }) else { return }
			while queue.contains(where: { $0.isPending }) {}
			for tab in tabs.filter({ $0.isPinned }) {}
			switch tabs.first(where: { $0.isPinned }) {
			default: break
			}
			if items.contains(where: { tabs.map({ $0.id }).contains($0) }) {}
			"""
		XCTAssertEqual(formatted(source, enabling: [TrailingClosures.ruleName], adjusting: movingLabeled), """
			guard let tab = tabs.first(where: { $0.isPinned }) else { return }
			while queue.contains(where: { $0.isPending }) {}
			for tab in tabs.filter({ $0.isPinned }) {}
			switch tabs.first(where: { $0.isPinned }) {
			default: break
			}
			if items.contains(where: { tabs.map { $0.id }.contains($0) }) {}
			""")
	}

	func testWhatStaysInside() {
		let source: String = """
			let store: Store = .init(initialState: .init(), reducer: { Feature() }, withDependencies: prepare)
			Scope(state: \\.toolbar, action: \\.toolbar, child: ToolbarFeature.init)
			sort(by: { $0 < $1 }, stable: true)
			"""
		XCTAssertEqual(formatted(source, enabling: [TrailingClosures.ruleName], adjusting: movingLabeled), source)
		XCTAssertEqual(messages(source, movingLabeled: true), [])
	}

	func testChainedLabeledClosureArgumentsStayInAWrappedCall() {
		let source: String = """
			let conversion: Conversion = .inline(
				extract: { $0?.id == id },
				embed: { item, isPresented in
					if !isPresented { item = nil }
				}
			)
			"""
		XCTAssertEqual(formatted(source, enabling: rules, adjusting: movingLabeled), source)
		XCTAssertEqual(messages(source, movingLabeled: true), [])
	}

	func testALoneMultilineLabeledClosureInAWrappedCallIsStillReported() {
		let source: String = """
			run(
				after: 2,
				perform: {
					work(arg)
				}
			)
			"""
		XCTAssertEqual(messages(source), [TrailingClosures.labeledSummary])
	}

	func testWrappedCallsLayOutAfterTheClosureMoves() {
		assertFixed("""
			DispatchQueue.main.async(group: group, qos: .default, flags: [], execute: {
				work()
			})
			""", """
			DispatchQueue.main.async(
				group: group,
				qos: .default,
				flags: []
			) {
				work()
			}
			""", movingLabeled: true)
	}

	func testOneLineClosuresTrailTogether() {
		assertFixed("""
			PointerTracker(onChange: { isInside = $0 }, onWindow: { window = $0 })
			Toggle(
				title,
				isOn: Binding(get: { offer.isOn }, set: { send(.set($0)) })
			)
			""", """
			PointerTracker { isInside = $0 } onWindow: { window = $0 }
			Toggle(
				title,
				isOn: Binding { offer.isOn } set: { send(.set($0)) }
			)
			""", movingLabeled: true)
	}

	func testAdjustCommentEnablesTheMoveForARegion() {
		assertFixed("""
			// format:adjust:next trailing-closures move-labeled-closures:true
			queue.async(execute: { work() })
			queue.async(execute: { work() })
			""", """
			// format:adjust:next trailing-closures move-labeled-closures:true
			queue.async { work() }
			queue.async(execute: { work() })
			""")
	}

	func testUnmovableShapesAreReported() {
		let source: String = """
			run(after: 2, {
				work()
			}, {
				cleanup()
			})
			sync(
				first,
				perform: {
					work()
				}
			)
			"""
		XCTAssertEqual(formatted(source, enabling: [TrailingClosures.ruleName], adjusting: movingLabeled), source)
		XCTAssertEqual(messages(source, movingLabeled: true), [TrailingClosures.mixedSummary, TrailingClosures.summary])
	}
}
