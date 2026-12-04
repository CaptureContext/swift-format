//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format. Ported from the arx-browser StyleChecker.
//
// Shared by the Composable Architecture rules, which are project-specific and opt-in.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

internal enum ArchitectureSupport {
	/// Whether `attributes` mark a feature: `@Feature`, or 1.x `@Reducer`, which legacy-reduce-into
	/// reports on its own.
	internal static func isFeature(_ attributes: AttributeListSyntax) -> Bool {
		attributes.contains { element in
			guard let attribute = element.as(AttributeSyntax.self) else { return false }
			return ["Feature", "Reducer"].contains(Self.attributeName(attribute))
		}
	}

	/// An attribute's name without a module qualifier: `Feature` for `@ComposableArchitecture.Feature`.
	internal static func attributeName(_ attribute: AttributeSyntax) -> String {
		if let member = attribute.attributeName.as(MemberTypeSyntax.self) {
			return member.name.text
		}
		return attribute.attributeName.trimmedDescription
	}

	/// The `Action` enum a feature declares, unless it composes a parent's with a type alias.
	internal static func actionEnum(of node: StructDeclSyntax) -> EnumDeclSyntax? {
		node.memberBlock.members
			.lazy
			.compactMap { $0.decl.as(EnumDeclSyntax.self) }
			.first { $0.name.text == "Action" }
	}
}
