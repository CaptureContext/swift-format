//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format. Ported from the arx-browser StyleChecker.
//
// Shared by the Composable Architecture rules, which are project-specific and opt-in.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

internal enum ArchitectureSupport {
	internal static let actionDomains: [String] = ["ui", "event", "delegate", "observation"]

	internal static func isReducer(_ attributes: AttributeListSyntax) -> Bool {
		attributes.contains { element in
			guard let attribute = element.as(AttributeSyntax.self) else { return false }
			return attribute.attributeName.trimmedDescription == "Reducer"
		}
	}
}
