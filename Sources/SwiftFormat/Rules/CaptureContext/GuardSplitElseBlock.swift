//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format. Ported from the arx-browser StyleChecker.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// An `else` on its own line under a condition that starts on the guard line takes a one-line
/// body.
///
/// Guide: guard-split-else-block (swift-style control-flow › Guard, "never use these shapes").
///
/// ```swift
/// // ❌
/// guard let pattern = loadAHAPPattern(named: "ShieldTransient")
/// else {
/// 	throw Failure.couldNotLoadAHAPPPattern
/// }
/// ```
///
/// Lint: Reports the `else`. There are two fixes, `guard condition else {` or moving the
/// conditions below `guard`, and choosing one is a judgement of the guard's weight, so this rule
/// doesn't format.
@_spi(Rules)
public final class GuardSplitElseBlock: SyntaxLintRule {
	public override class var ruleName: String { "guard-split-else-block" }

	internal static let summary: String = "An `else` on its own line under a condition that starts on the guard line takes a one-line body; write `guard condition else {` or move the conditions below `guard`."

	private var lines: SourceLines?

	public override func visit(_ node: GuardStmtSyntax) -> SyntaxVisitorContinueKind {
		let file: SourceLines = .of(node, cache: &lines)
		let guardLine: Int = file.startLine(of: node.guardKeyword)
		let conditionsStartOnGuardLine: Bool = node.conditions.first
			.map { file.startLine(of: $0) == guardLine }
			?? false

		let elseLine: Int = file.startLine(of: node.elseKeyword)
		let bodyIsMultiline: Bool = file.startLine(of: node.body.leftBrace) < file.startLine(of: node.body.rightBrace)

		if conditionsStartOnGuardLine, elseLine > file.endLine(of: node.conditions), bodyIsMultiline {
			diagnose("\(Self.summary)", on: node.elseKeyword)
		}

		return .visitChildren
	}
}
