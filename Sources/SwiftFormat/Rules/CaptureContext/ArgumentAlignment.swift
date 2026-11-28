//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format. Ported from the arx-browser StyleChecker.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// Put every argument or parameter on its own line after the opening parenthesis, or all of them
/// on its line.
///
/// Guide: argument-alignment, function-declarations (swift-style calls-and-operators › Function
/// calls, Objective-C-style alignment).
///
/// ```swift
/// // ❌
/// someFunction(arg1: 0
/// 	arg2: 1)
/// ```
///
/// Lint: Reports the opening parenthesis. Whether the list goes on one line or one per line
/// depends on its visual weight, which the guide leaves to judgement.
@_spi(Rules)
public final class ArgumentAlignment: SyntaxLintRule {
	public override class var ruleName: String { "argument-alignment" }

	internal static let summary: String = "Put every argument or parameter on its own line after the opening parenthesis, or all of them on its line."

	private var lines: SourceLines?

	public override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
		guard let leftParen = node.leftParen else { return .visitChildren }

		let file: SourceLines = .of(node, cache: &lines)
		checkAlignment(open: leftParen, starts: node.arguments.map { file.startLine(of: $0) }, file: file)
		return .visitChildren
	}

	public override func visit(_ node: FunctionParameterClauseSyntax) -> SyntaxVisitorContinueKind {
		let file: SourceLines = .of(node, cache: &lines)
		checkAlignment(open: node.leftParen, starts: node.parameters.map { file.startLine(of: $0) }, file: file)
		return .visitChildren
	}

	private func checkAlignment(
		open: TokenSyntax,
		starts: [Int],
		file: SourceLines
	) {
		let openLine: Int = file.startLine(of: open)

		guard
			starts.count > 1,
			starts[0] == openLine,
			starts.dropFirst().contains(where: { $0 > openLine })
		else { return }

		diagnose("\(Self.summary)", on: open)
	}
}
