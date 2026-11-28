//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format. Ported from the arx-browser StyleChecker.
//
//===----------------------------------------------------------------------===//

import Foundation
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
/// Three or more conditions on the `guard` line are listed the same way:
///
/// ```swift
/// // ❌
/// guard isSidebarEnabled, isToolbarVisible, !isContentLoading else { return }
///
/// // ✅
/// guard
/// 	isSidebarEnabled,
/// 	isToolbarVisible,
/// 	!isContentLoading
/// else { return }
/// ```
///
/// Two conditions on the `guard` line stay as written. A guard that shares its line with other
/// code (a one-line closure) is left alone.
///
/// Format: Gives every condition its own line one level in from `guard`, the first one included,
/// moving each condition's continuation lines with it, and puts `else` on its own line at the
/// guard's indentation when it shares the last condition's line. The guide page asks for exactly
/// this: "`guard` stands alone and every condition starts on its own line". A guard whose
/// conditions hold a multiline string literal, or that has a comment after `guard`, is reported
/// but not moved.
@_spi(Rules)
public final class GuardConditionOnKeywordLine: SyntaxFormatRule {
	public override class var ruleName: String { "guard-condition-on-keyword-line" }

	public static let summary: String = "When a guard's conditions take several lines, put the first one on the line after `guard` too."

	public static let listSummary: String = "List three or more guard conditions one per line under `guard`."

	public override func visit(_ node: SourceFileSyntax) -> SourceFileSyntax {
		let collector: GuardConditionOnKeywordLineCollector = .init(rule: self, tree: node)
		collector.walk(node)
		return isRewriting ? collector.edits.apply(to: node) : node
	}
}

private final class GuardConditionOnKeywordLineCollector: SyntaxVisitor {
	let rule: GuardConditionOnKeywordLine
	let edits: LayoutEdits

	init(rule: GuardConditionOnKeywordLine, tree: SourceFileSyntax) {
		self.rule = rule
		self.edits = .init(for: tree)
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

		// Three or more conditions on the `guard` line are listed under it (guard-trivial-else-block:
		// "With more, listing them one per line under `guard` is generally better"). A guard that
		// shares its line with other code, such as a one-line closure, is left alone.
		let crowdsTheGuardLine: Bool = !laterConditionStartsLine
		&& conditions.count >= 3
		&& node.guardKeyword.startsLine

		guard laterConditionStartsLine || crowdsTheGuardLine else { return .visitChildren }

		rule.diagnose(
			crowdsTheGuardLine ? "\(GuardConditionOnKeywordLine.listSummary)" : "\(GuardConditionOnKeywordLine.summary)",
			on: node.guardKeyword
		)

		let holdsMultilineString: Bool = node.conditions.tokens(viewMode: .sourceAccurate)
			.contains { $0.tokenKind == .multilineStringQuote }

		guard
			!holdsMultilineString,
			!node.guardKeyword.trailingTrivia.hasAnyComments,
			!firstToken.leadingTrivia.hasAnyComments
		else { return .visitChildren }

		let guardIndentation: String = node.guardKeyword.lineIndentation
		let conditionIndentation: String = guardIndentation + rule.context.indentationUnit

		edits.setTrailingTrivia(node.guardKeyword.trailingTrivia.withoutTrailingWhitespace, of: node.guardKeyword)

		for condition in conditions {
			guard
				let start = condition.firstToken(viewMode: .sourceAccurate),
				let previous = start.previousToken(viewMode: .sourceAccurate)
			else { continue }

			if let indentation = start.leadingTrivia.indentationAfterLastNewline {
				// A condition that starts a line moves with its continuation lines.
				edits.setIndentation(conditionIndentation, of: start)
				edits.shiftContinuationLines(of: condition, from: indentation, to: conditionIndentation)
				continue
			}

			// A condition that shares a line, the first one included, gets a line of its own. Its
			// continuation lines were laid out against some other line, so the shallowest of them,
			// usually the closing bracket, comes to the condition's indentation and the rest keep
			// their place relative to it.
			guard !edits.trailingTrivia(of: previous).hasAnyComments else { continue }

			edits.setTrailingTrivia(edits.trailingTrivia(of: previous).withoutTrailingWhitespace, of: previous)
			edits.setLeadingTrivia(edits.newLine(indentation: conditionIndentation), of: start)

			let continuation: [String] = condition.tokens(viewMode: .sourceAccurate)
				.dropFirst()
				.compactMap { $0.leadingTrivia.indentationAfterLastNewline }

			if let shallowest = continuation.min(by: { $0.count < $1.count }) {
				edits.shiftContinuationLines(of: condition, from: shallowest, to: conditionIndentation)
			}
		}

		// `else` closes the list at the guard's indentation.
		if !node.elseKeyword.leadingTrivia.hasNewline, let previous = node.elseKeyword.previousToken(viewMode: .sourceAccurate) {
			edits.setTrailingTrivia(edits.trailingTrivia(of: previous).withoutTrailingWhitespace, of: previous)
			edits.setLeadingTrivia(edits.newLine(indentation: guardIndentation), of: node.elseKeyword)
		}

		// Listed, each condition is measured on its own: an `else` statement more than 16 characters
		// longer than the longest one gets a block, as guard-complex-else-block would ask next.
		if crowdsTheGuardLine {
			let shape: GuardShape = .init(node, measure: rule.context.lineMeasure)
			let longest: Int = conditions
				.flatMap { $0.condition.trimmedDescription.split(whereSeparator: \.isNewline) }
				.map { $0.trimmingCharacters(in: .whitespaces).count }
				.max() ?? 0

			if
				!shape.bodyIsMultiline,
				!shape.bodyHasComment,
				!shape.trailingComment,
				let length = shape.statementLength,
				length > longest + GuardShape.elseAllowance
			{
				edits.expandBody(of: shape, unit: rule.context.indentationUnit)
			}
		}

		return .visitChildren
	}
}
