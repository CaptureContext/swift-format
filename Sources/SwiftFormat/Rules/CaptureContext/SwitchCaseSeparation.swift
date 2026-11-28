//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format. Ported from the arx-browser StyleChecker.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// Separate a switch's cases consistently: a blank line before every case after the first, or
/// before none.
///
/// Guide: switch-case-separation (swift-style control-flow › Vertical whitespace, Switch).
///
/// "If any branch or case is sufficiently complex to benefit from separation, promote the whole
/// construct to expanded layout." The author's blank line marks that judgement, so a switch with
/// one is expanded, and a switch with none is left compact.
///
/// Cases inside `#if` have the directive's lines around them; such switches are left alone.
///
/// Format: Opens a blank line above each case that lacks one, above its comments, which belong to
/// it.
@_spi(Rules)
public final class SwitchCaseSeparation: SyntaxFormatRule {
	public override class var ruleName: String { "switch-case-separation" }

	public static let summary: String = "Separate a switch's cases consistently: a blank line before every case after the first, or before none."

	public static let message: String = "This case has no blank line before it while another case of the switch has one; "
	+ "an expanded switch separates every case after the first."

	public override func visit(_ node: SourceFileSyntax) -> SourceFileSyntax {
		let collector: SwitchCaseSeparationCollector = .init(rule: self, lines: .init(node), tree: node)
		collector.walk(node)
		return isRewriting ? collector.edits.apply(to: node) : node
	}
}

private final class SwitchCaseSeparationCollector: SyntaxVisitor {
	let rule: SwitchCaseSeparation
	let file: SourceLines
	let edits: LayoutEdits

	init(
		rule: SwitchCaseSeparation,
		lines: SourceLines,
		tree: SourceFileSyntax
	) {
		self.rule = rule
		self.edits = .init(for: tree)
		self.file = lines
		super.init(viewMode: .sourceAccurate)
	}

	override func visit(_ node: SwitchExprSyntax) -> SyntaxVisitorContinueKind {
		var cases: [SwitchCaseSyntax] = []

		for element in node.cases {
			guard let switchCase = element.as(SwitchCaseSyntax.self) else { return .visitChildren }
			cases.append(switchCase)
		}

		let followers: ArraySlice<SwitchCaseSyntax> = cases.dropFirst()
		let separation: [Bool] = followers.map { file.isBlank(line: file.firstLineIncludingComments(of: $0) - 1) }
		guard separation.contains(true), separation.contains(false) else { return .visitChildren }

		for (switchCase, isSeparated) in zip(followers, separation) where !isSeparated {
			guard rule.shouldFormat(switchCase) else { continue }

			rule.diagnose("\(SwitchCaseSeparation.message)", on: switchCase)

			guard
				let first = switchCase.firstToken(viewMode: .sourceAccurate),
				let trivia = first.leadingTrivia.addingBlankLine()
			else { continue }

			edits.setLeadingTrivia(trivia, of: first)
		}

		return .visitChildren
	}
}
