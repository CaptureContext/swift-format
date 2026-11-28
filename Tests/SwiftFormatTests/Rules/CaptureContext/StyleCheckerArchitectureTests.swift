//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// Ported from arx-browser Packages/tools/Tests/StyleCheckerTests/ArchitectureRuleTests.swift. The sources and
// expectations are unchanged; only the harness differs.
//
//===----------------------------------------------------------------------===//

import Foundation
@_spi(Rules) import SwiftFormat
import XCTest

/// The Composable Architecture conventions in `.agents/AGENTS.md`.
final class StyleCheckerArchitectureTests: CaptureContextRuleTestCase {
	func testConventionalFeaturePasses() {
		let source: String = """
			@Reducer
			public struct DownloadsFeature {
				@CasePathable
				public enum Action: Sendable {
					case soundOutcomes
					case ui(UI)
					case event(Event)
					case delegate(Delegate)
					case observation(ObservationAction<Observation>)

					public enum UI: Sendable {}

					public enum Event: Sendable {}

					public enum Delegate: Sendable {}

					public enum Observation: Sendable {}
				}

				public var body: some ReducerOf<Self> {
					Pullback(\\.ui.openDownloads) { state in
						state.isPresented = true
						return .none
					}

					Reduce { state, _ in
						state.publish()
						return .none
					}

					Reduce { state, action in
						guard action.is(\\.main.ui.task) else { return .none }
						return state.load()
					}
				}
			}

			@Reducer
			final class StyleCheckerArchitectureTests: CaptureContextRuleTestCase {
				internal typealias Action = AppFeature.Action
			}
			"""

		XCTAssert(ruleIDs(in: source).isEmpty)
	}

	func testMissingActionDomains() {
		let source: String = """
			@Reducer
			public struct FloatingSiteMenu {
				public enum Action: Sendable {
					case siteMenu(SiteMenuFeature.Action)
					case ui(UI)
					case delegate(Delegate)
				}
			}
			"""

		let findings: [Finding] = self.findings(in: source, enabling: [ActionDomains.ruleName])

		XCTAssertEqual(findings.compactMap(\.location?.line), [3])
		XCTAssert(findings.first?.message.text.contains("`event`, `observation`") == true)
	}

	func testSwitchOverActionsInReduce() {
		let source: String = """
			@Reducer
			public struct MainFeature {
				public var body: some ReducerOf<Self> {
					Reduce { state, action in
						switch action {
						case .ui(.appeared):
							return .none

						default:
							return .none
						}
					}

					Reduce { state, action in
						switch state.mode {
						case .idle: return .none
						case .busy: return .none
						}
					}
				}
			}
			"""

		XCTAssertEqual(lines(ReduceSwitch.self, in: source), [5])
	}

	func testLegacyTCAConventions() {
		let source: String = """
			@Reducer
			public struct CounterReducer {
				public enum Action: Equatable, Sendable {
					case ui(UI)
					case event(Event)
					case delegate(Delegate)
					case observation(Observation)

					public enum UI: Sendable {}

					public enum Event: Sendable {}

					public enum Delegate: Sendable {}

					public enum Observation: Sendable {}
				}

				public func reduce(into state: inout State, action: Action) -> Effect<Action> {
					.none
				}
			}

			struct CounterView {
				var body: some View {
					WithViewStore(store, observe: { $0 }) { viewStore in
						Text("\\(viewStore.count)")
					}
				}
			}
			"""

		XCTAssertEqual(lines(ReducerNameSuffix.self, in: source), [2])
		XCTAssertEqual(lines(ReducerActionEquatable.self, in: source), [3])
		XCTAssertEqual(lines(LegacyReduceInto.self, in: source), [18])
		XCTAssertEqual(lines(LegacyViewStore.self, in: source), [25])
	}

	func testActionEnumsOutsideReducersMayBeEquatable() {
		let source: String = """
			public struct DownloadsPage: View {
				public enum Action: Equatable, Sendable {
					case open
				}
			}
			"""

		XCTAssert(ruleIDs(in: source).isEmpty)
	}
}
