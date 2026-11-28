//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format. Ported from the arx-browser StyleChecker.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// Give a reducer's actions the `ui`, `event`, `delegate` and `observation` domains, keeping empty
/// domains.
///
/// Source: arx-browser `.agents/AGENTS.md` (feature actions). Project-specific, so opt-in.
///
/// Reducers that compose a parent's domain declare `typealias Action` and have no enum to check.
///
/// Lint: Reports the `Action` enum's name.
@_spi(Rules)
public final class ActionDomains: SyntaxLintRule {
	public override class var ruleName: String { "action-domains" }

	public override class var isOptIn: Bool { true }

	internal static let summary: String = "Give a reducer's actions the `ui`, `event`, `delegate` and `observation` domains, keeping empty domains."

	public override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind {
		guard
			ArchitectureSupport.isReducer(node.attributes),
			let action = ReducerActionEquatable.actionEnum(of: node)
		else { return .visitChildren }

		let caseNames: Set<String> = .init(
			action.memberBlock.members
				.compactMap { $0.decl.as(EnumCaseDeclSyntax.self) }
				.flatMap(\.elements)
				.map(\.name.text)
		)

		let missing: [String] = ArchitectureSupport.actionDomains.filter { !caseNames.contains($0) }
		guard !missing.isEmpty else { return .visitChildren }

		let domains: String = missing.map { "`\($0)`" }.joined(separator: ", ")
		diagnose("`\(node.name.text).Action` has no \(domains) domain; keep all four, empty when unused.", on: action.name)

		return .visitChildren
	}
}
