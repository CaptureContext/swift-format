//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format. Ported from the arx-browser StyleChecker.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// When a guard's conditions take several lines, put the first one on the line after `guard`
/// too.
///
/// Guide: guard-condition-on-keyword-line (swift-style control-flow › Guard, "never use these
/// shapes").
///
/// ```swift
/// // ❌
/// guard let self,
/// 	let firstInt,
/// 	firstInt.isMultiple(of: 2)
/// else { return nil }
///
/// // ✅
/// guard
/// 	let self,
/// 	let firstInt,
/// 	firstInt.isMultiple(of: 2)
/// else { return nil }
/// ```
///
/// Format: Moves the first condition below `guard`, indents every condition that starts a line
/// one level in from `guard` (moving its continuation lines with it), and puts `else` on its own
/// line at the guard's indentation when it shares the last condition's line. A guard whose
/// conditions hold a multiline string literal, or that has a comment after `guard`, is reported
/// but not moved.
@_spi(Rules)
public final class GuardConditionOnKeywordLine: SyntaxFormatRule {
	public override class var ruleName: String { "guard-condition-on-keyword-line" }

	internal static let summary: String = "When a guard's conditions take several lines, put the first one on the line after `guard` too."

	public override func visit(_ node: SourceFileSyntax) -> SourceFileSyntax {
		let collector: GuardConditionOnKeywordLineCollector = .init(rule: self)
		collector.walk(node)
		return isRewriting ? collector.edits.apply(to: node) : node
	}
}

private final class GuardConditionOnKeywordLineCollector: SyntaxVisitor {
	let rule: GuardConditionOnKeywordLine
	let edits: LayoutEdits = .init()

	init(rule: GuardConditionOnKeywordLine) {
		self.rule = rule
		super.init(viewMode: .sourceAccurate)
	}

	override func visit(_ node: GuardStmtSyntax) -> SyntaxVisitorContinueKind {
		let conditions: [ConditionElementSyntax] = Array(node.conditions)

		guard
			rule.shouldFormat(node),
			let first = conditions.first,
			let firstToken = first.firstToken(viewMode: .sourceAccurate),
			!firstToken.leadingTrivia.hasNewline
		else { return .visitChildren }

		// A later condition on a later line: since the first condition is on the guard line, some
		// token after it, up to where the last condition starts, begins a line.
		guard
			conditions.count > 1,
			let lastStart = conditions.last?.firstToken(viewMode: .sourceAccurate)
		else { return .visitChildren }

		let laterConditionStartsLine: Bool = node.conditions.tokens(viewMode: .sourceAccurate)
			.dropFirst()
			.prefix { $0.position <= lastStart.position }
			.contains { $0.leadingTrivia.hasNewline }

		guard laterConditionStartsLine else { return .visitChildren }

		rule.diagnose("\(GuardConditionOnKeywordLine.summary)", on: node.guardKeyword)

		let holdsMultilineString: Bool = node.conditions.tokens(viewMode: .sourceAccurate)
			.contains { $0.tokenKind == .multilineStringQuote }

		guard
			!holdsMultilineString,
			!node.guardKeyword.trailingTrivia.hasAnyComments,
			!firstToken.leadingTrivia.hasAnyComments
		else { return .visitChildren }

		let guardIndentation: String = node.guardKeyword.lineIndentation
		let conditionIndentation: String = guardIndentation + rule.context.indentationUnit

		// The first condition moves below `guard`, and its own continuation lines move one level in.
		edits.setTrailingTrivia(node.guardKeyword.trailingTrivia.withoutTrailingWhitespace, of: node.guardKeyword)
		edits.setLeadingTrivia(Trivia(pieces: [.newlines(1)] + Trivia(indentation: conditionIndentation).pieces), of: firstToken)
		edits.shiftContinuationLines(of: first, from: guardIndentation, to: conditionIndentation)

		for condition in conditions.dropFirst() {
			guard
				let start = condition.firstToken(viewMode: .sourceAccurate),
				let indentation = start.leadingTrivia.indentationAfterLastNewline
			else { continue }

			edits.setIndentation(conditionIndentation, of: start)
			edits.shiftContinuationLines(of: condition, from: indentation, to: conditionIndentation)
		}

		// `else` closes the list at the guard's indentation.
		if !node.elseKeyword.leadingTrivia.hasNewline, let previous = node.elseKeyword.previousToken(viewMode: .sourceAccurate) {
			edits.setTrailingTrivia(edits.trailingTrivia(of: previous).withoutTrailingWhitespace, of: previous)
			edits.setLeadingTrivia(Trivia(pieces: [.newlines(1)] + Trivia(indentation: guardIndentation).pieces), of: node.elseKeyword)
		}

		return .visitChildren
	}
}
