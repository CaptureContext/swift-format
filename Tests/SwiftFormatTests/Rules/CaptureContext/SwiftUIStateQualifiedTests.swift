//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// Examples from content/style-guide/swift/swiftui-state-qualified.md, with `{ ... }` bodies
// written out so they parse.
//
//===----------------------------------------------------------------------===//

@_spi(Rules) import SwiftFormat
import _SwiftFormatTestSupport

final class SwiftUIStateQualifiedTests: CaptureContextRuleTestCase {
	private var message: String { SwiftUIStateQualified.summary }

	func testStateInViews() {
		assertStyleFormatting(
			SwiftUIStateQualified.self,
			input: """
				internal struct PlayerView: View {
					1️⃣@State
					private var isFullScreen: Bool = false

					internal var body: some View { EmptyView() }
				}

				internal struct SettingsView: View {
					2️⃣@State
					private var model: SettingsModel = .init()

					internal var body: some View { EmptyView() }
				}
				""",
			expected: """
				internal struct PlayerView: View {
					@SwiftUI.State
					private var isFullScreen: Bool = false

					internal var body: some View { EmptyView() }
				}

				internal struct SettingsView: View {
					@SwiftUI.State
					private var model: SettingsModel = .init()

					internal var body: some View { EmptyView() }
				}
				""",
			findings: [
				FindingSpec("1️⃣", message: message),
				FindingSpec("2️⃣", message: message),
			]
		)
	}

	func testStateNextToAReducersStateType() {
		assertStyleFormatting(
			SwiftUIStateQualified.self,
			input: """
				@Reducer
				internal struct Feature {
					@ObservableState
					internal struct State: Equatable {}
				}

				internal struct FeatureView: View {
					1️⃣@State private var isExpanded: Bool = false

					internal var body: some View { EmptyView() }
				}
				""",
			expected: """
				@Reducer
				internal struct Feature {
					@ObservableState
					internal struct State: Equatable {}
				}

				internal struct FeatureView: View {
					@SwiftUI.State private var isExpanded: Bool = false

					internal var body: some View { EmptyView() }
				}
				""",
			findings: [FindingSpec("1️⃣", message: message)]
		)
	}
}
