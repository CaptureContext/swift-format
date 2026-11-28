//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format. Ported from the arx-browser StyleChecker.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// Avoid multiline boolean condition lists in `if`.
///
/// Guide: if-multiline-conditions (swift-style control-flow › If).
///
/// ```swift
/// // ❌
/// if
/// 	state.isReady,
/// 	state.spaces[id: spaceID] == nil
/// {
/// ```
///
/// A list with a binding (`if let`, `if case`) can't be extracted into a named value, so it may
/// take the guard's layout: "apply the same visual-separation approach to other conditional
/// statements" (control-flow › Conditional statements).
///
/// Lint: Reports the `if`. Extracting a named value is a rewrite of the code, not of its layout.
@_spi(Rules)
public final class IfMultilineConditions: SyntaxLintRule {
	public override class var ruleName: String { "if-multiline-conditions" }

	internal static let summary: String = "Avoid multiline boolean condition lists in `if`: keep short conditions on one line, or extract a named local value. A list with a binding may take the guard's layout."

	private var lines: SourceLines?

	public override func visit(_ node: IfExprSyntax) -> SyntaxVisitorContinueKind {
		guard node.conditions.count > 1 else { return .visitChildren }

		let bindsValues: Bool = node.conditions.contains { element in
			switch element.condition {
			case .optionalBinding, .matchingPattern: true
			case .expression, .availability: false
			}
		}

		guard !bindsValues else { return .visitChildren }

		let file: SourceLines = .of(node, cache: &lines)
		let ifLine: Int = file.startLine(of: node.ifKeyword)
		let spansLines: Bool = node.conditions.contains { file.startLine(of: $0) != ifLine }

		if spansLines {
			diagnose("\(Self.summary)", on: node.ifKeyword)
		}

		return .visitChildren
	}
}
