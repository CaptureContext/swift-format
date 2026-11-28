//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format. Ported from the arx-browser StyleChecker, then given a fix.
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
/// someFunction(arg1: 0,
/// 	arg2: 1)
///
/// // ✅
/// someFunction(
/// 	arg1: 0,
/// 	arg2: 1
/// )
/// ```
///
/// Format: The author already broke the list, so every element gets its own line one level in,
/// and `)` its own line. A list holding a comment or a multiline string literal is reported but not
/// moved. Whether an inline list should break is `argument-layout`'s and
/// `function-declarations`'.
@_spi(Rules)
public final class ArgumentAlignment: SyntaxFormatRule {
	public override class var ruleName: String { "argument-alignment" }

	public static let summary: String = "Put every argument or parameter on its own line after the opening parenthesis, or all of them on its line."

	public override func visit(_ node: SourceFileSyntax) -> SourceFileSyntax {
		let collector: ArgumentAlignmentCollector = .init(rule: self, tree: node)
		collector.walk(node)
		return isRewriting ? collector.edits.apply(to: node) : node
	}
}

private final class ArgumentAlignmentCollector: SyntaxVisitor {
	let rule: ArgumentAlignment
	let edits: LayoutEdits

	init(rule: ArgumentAlignment, tree: SourceFileSyntax) {
		self.rule = rule
		self.edits = .init(for: tree)
		super.init(viewMode: .sourceAccurate)
	}

	override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
		if let list = ListShape(call: node) { check(list, node: Syntax(node)) }
		return .visitChildren
	}

	override func visit(_ node: MacroExpansionExprSyntax) -> SyntaxVisitorContinueKind {
		if let list = ListShape(macro: node) { check(list, node: Syntax(node)) }
		return .visitChildren
	}

	override func visit(_ node: FunctionParameterClauseSyntax) -> SyntaxVisitorContinueKind {
		check(ListShape(clause: node), node: Syntax(node))
		return .visitChildren
	}

	private func check(
		_ list: ListShape,
		node: Syntax
	) {
		guard rule.shouldFormat(node), list.isObjectiveCStyle else { return }

		rule.diagnose("\(ArgumentAlignment.summary)", on: list.leftParen)

		guard !list.holdsUnmovableContent else { return }
		edits.expand(list, unit: rule.context.indentationUnit)
	}
}
