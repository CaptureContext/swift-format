//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// First ported from arx-browser Packages/tools/Tests/StyleCheckerTests/ArchitectureRuleTests.swift,
// then moved to ComposableArchitecture 2.0 (TCA26) with the guide's swift-composable-architecture
// pages.
//
//===----------------------------------------------------------------------===//

import Foundation
@_spi(Rules) import SwiftFormat
import XCTest

/// The Composable Architecture rules: the guide's swift-composable-architecture pages.
final class StyleCheckerArchitectureTests: CaptureContextRuleTestCase {
	private static let architectureRules: Set<String> = [
		ReduceSwitch.ruleName,
		ReducerNameSuffix.ruleName,
		ReducerActionEquatable.ruleName,
		LegacyReduceInto.ruleName,
		LegacyViewStore.ruleName,
		TCAFeatureLayout.ruleName,
	]

	private func architectureFindings(in source: String) -> [String] {
		findings(in: source, enabling: Self.architectureRules).map { "\($0.location?.line ?? 0): \($0.message.text)" }
	}

	// MARK: - A 2.0 feature

	func testConventionalFeaturePasses() {
		let source: String = """
			@Feature
			public struct DownloadsFeature {
				/// The user closed Downloads; the parent hides it.
				private let onClose: () throws -> Void

				@Dependency(\\.downloadsClient)
				private var downloadsClient

				public init(onClose: @escaping () throws -> Void) {
					self.onClose = onClose
				}

				@ValueObservable
				public struct State {
					public var isPresented: Bool
				}

				@CasePathable
				public enum Action: Sendable {
					case ui(UI)
					case loaded([Download])

					public enum UI: Sendable {
						case openDownloads
					}
				}

				public var body: some Feature {
					Pullback(\\.ui.openDownloads) { state in
						state.isPresented = true
					}

					Update { state, _ in
						state.publish()
					}

					Update { state, action in
						guard action.is(\\.ui.openDownloads) else { return }
						store.addTask { try await downloadsClient.load() }
					}

					Scope(\\.toolbar, ToolbarFeature.init)
				}

				private let formatter: ByteCountFormatter = .init()
			}

			extension DownloadsFeature {
				@Feature
				public struct Row {
					public init() {}
				}
			}

			@Feature
			public enum DownloadsPath {
				case details(DetailsFeature)
			}
			"""

		XCTAssertEqual(architectureFindings(in: source), [])
	}

	func testActionEnumsOutsideFeaturesMayBeEquatable() {
		let source: String = """
			public struct DownloadsPage: View {
				public enum Action: Equatable, Sendable {
					case open
				}
			}
			"""

		XCTAssertEqual(architectureFindings(in: source), [])
	}

	// MARK: - reduce-switch

	func testSwitchOverActionsInUpdate() {
		let source: String = """
			@Feature
			public struct MainFeature {
				public var body: some Feature {
					Update { state, action in
						switch action {
						case .ui(.appeared):
							state.isVisible = true

						default:
							break
						}
					}

					Update { state, action in
						switch state.mode {
						case .idle: break
						case .busy: break
						}
					}
				}
			}
			"""

		XCTAssertEqual(lines(ReduceSwitch.self, in: source), [5])
	}

	// MARK: - reducer-name-suffix, reducer-action-equatable

	func testFeatureNamesAndActions() {
		let source: String = """
			@Feature
			public struct CounterReducer {
				public enum Action: Equatable, Sendable {
					case ui(UI)
				}
			}

			@Feature
			public enum SettingsPathReducer {}

			@ComposableArchitecture.Feature
			public struct Counter {}
			"""

		XCTAssertEqual(lines(ReducerNameSuffix.self, in: source), [2, 9])
		XCTAssertEqual(lines(ReducerActionEquatable.self, in: source), [3])
	}

	// MARK: - legacy-reduce-into, legacy-view-store

	func testLegacyAPIIsReported() {
		let source: String = """
			@Reducer
			public struct Counter {
				@ObservableState
				public struct State {
					@Presents var alert: AlertState<Action.Alert>?
				}

				public enum Action {
					case alert(PresentationAction<Alert>)
					case observation(ObservationAction<Observation>)
				}

				public var body: some ReducerOf<Self> {
					BindingReducer()
					CombineReducers {
						Reduce { state, action in
							.run { send in
								await send(.loaded)
							}
							.cancellable(id: CancelID.load)
						}
					}
					.ifLet(\\.$alert, action: \\.alert)
					Scope(state: \\.child, action: \\.child) {
						Child()
					}
					.cached()
				}

				public func reduce(into state: inout State, action: Action) -> Effect<Action> {
					.cancel(id: CancelID.load)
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

		XCTAssertEqual(
			findings(in: source, enabling: [LegacyReduceInto.ruleName]).map { "\($0.location?.line ?? 0): \($0.message.text)" },
			[
				"1: Replace 1.x `@Reducer` with `@Feature`.",
				"3: Replace 1.x `@ObservableState` with `@ValueObservable`.",
				"5: Replace 1.x `@Presents` with a plain optional and `ifLet(\\.child)`.",
				"9: Replace 1.x `PresentationAction` with a plain optional and `ifLet(\\.child)`.",
				"10: Replace 1.x `ObservationAction` with `onMount`.",
				"13: Replace 1.x `ReducerOf` with `some Feature`.",
				"14: Replace 1.x `BindingReducer` with `$store.value` and `onChange(of:)`.",
				"15: Replace 1.x `CombineReducers` with `Features`.",
				"16: Replace 1.x `Reduce` with `Update` or `Pullback`.",
				"17: Replace 1.x `.run` with `store.addTask { … }`.",
				"20: Replace 1.x `.cancellable` with `@StoreTaskID` and `store.addTask(id:)`.",
				"23: Replace 1.x `state:` and `action:` arguments with one key path: `ifLet(\\.child)`.",
				"24: Replace 1.x `state:` and `action:` arguments with one key path: `Scope(\\.child)`.",
				"27: Replace 1.x `.cached` with nothing: drop it.",
				"30: Replace 1.x `reduce(into:action:)` with a `body` of `Update` and `Pullback` handlers.",
				"30: Replace 1.x `Effect` with `store.addTask` in a handler that returns nothing.",
				"31: Replace 1.x `.cancel` with `@StoreTaskID` and `store.addTask(id:)`.",
			]
		)
		XCTAssertEqual(lines(LegacyViewStore.self, in: source), [37])
	}

	func testSimilarNamesOutsideTheLegacyAPIPass() {
		let source: String = """
			enum Effect {}

			func apply(_ effect: Effect) {}

			let result = process.run()
			let tasks = queue.cancel(task)
			let value = cache.cached(for: key)
			"""

		XCTAssertEqual(lines(LegacyReduceInto.self, in: source), [])
	}

	// MARK: - tca-feature-layout

	func testFeatureMembersOutOfOrder() {
		let source: String = """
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
			"""

		XCTAssertEqual(architectureFindings(in: source), [
			"12: Move `@Dependency` properties above `Action`: lay a feature out as stored properties, `@Dependency` properties, `init`, `State`, `Action`, `body`, then helpers.",
		])
	}

	func testFeatureMembersInNoOrder() {
		let source: String = """
			@Feature
			public struct SettingsFeature {
				public var body: some Feature {}

				@Dependency(\\.profileClient)
				private var profileClient

				public enum Action: Sendable {}

				private let onSignOut: () throws -> Void

				public init(onSignOut: @escaping () throws -> Void) {}

				@ValueObservable
				public struct State {}
			}
			"""

		XCTAssertEqual(lines(TCAFeatureLayout.self, in: source), [6])
	}

	func testFeaturePropertiesArePrivate() {
		let source: String = """
			@Feature
			public struct SettingsFeature {
				public let onSignOut: () throws -> Void

				@Dependency(\\.profileClient)
				public var profileClient

				internal static let defaultName: String = "Settings"

				public init(onSignOut: @escaping () throws -> Void) {
					self.onSignOut = onSignOut
				}

				public var body: some Feature {}

				public var isEmpty: Bool { true }
			}
			"""

		XCTAssertEqual(findings(in: source, enabling: [TCAFeatureLayout.ruleName]).map(\.message.text), [
			"Make `onSignOut` private: a feature's properties are for its own handlers.",
			"Make `profileClient` private: a feature's properties are for its own handlers.",
		])
	}

	func testNestedFeatureInsideItsParent() {
		let source: String = """
			@Feature
			public struct SettingsFeature {
				@Feature
				public struct AccountSettingsFeature {}
			}
			"""

		XCTAssertEqual(findings(in: source, enabling: [TCAFeatureLayout.ruleName]).map(\.message.text), [
			"Declare `AccountSettingsFeature` in an extension of `SettingsFeature`, not inside it.",
		])
	}

	func testLocalFeatureNamesItsParentDomainFirst() {
		let source: String = """
			@Feature
			internal struct TabTearOff {
				internal typealias State = MainFeature.State
				internal typealias Action = MainFeature.Action

				private let onDelegate: MainFeature.OnDelegate

				internal init(onDelegate: @escaping MainFeature.OnDelegate) {
					self.onDelegate = onDelegate
				}

				internal var body: some Feature {}
			}
			"""

		XCTAssertEqual(lines(TCAFeatureLayout.self, in: source), [])
	}

	func testHelpersAfterBodyAndOtherTypesAnywherePass() {
		let source: String = """
			@Feature
			public struct SearchFeature {
				private let onPick: (Result) throws -> Void

				public init(onPick: @escaping (Result) throws -> Void) {
					self.onPick = onPick
				}

				public enum Mode: Sendable {}

				@ValueObservable
				public struct State {}

				public typealias Action = AppFeature.Action

				public var body: some Feature {}

				private var formatter: DateFormatter { .init() }

				private func title(for result: Result) -> String { result.title }
			}
			"""

		XCTAssertEqual(lines(TCAFeatureLayout.self, in: source), [])
	}
}
