//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// A switch lays its cases out one way: every body on the case line, or every body on the line
/// after its case.
///
/// Guide: switch-case-layout (swift-style control-flow › Switch).
///
/// ```swift
/// // ❌ a complex case in a compact switch
/// switch action {
/// case .open: openWindow()
/// case let .move(window, space):
/// 	window.setFrame(layout.frame(for: window, in: space))
/// 	store.send(.moved(window.id))
/// }
///
/// // ✅
/// switch action {
/// case .open:
/// 	openWindow()
/// case let .move(window, space):
/// 	window.setFrame(layout.frame(for: window, in: space))
/// 	store.send(.moved(window.id))
/// }
/// ```
///
/// The layout follows what the switch already shows, so no length is measured:
/// - a blank line between cases makes it expanded: every body on the next line (and
///   `switch-case-separation` puts a blank line before every case);
/// - otherwise a body on its own line makes it medium: every body on the next line;
/// - otherwise it is compact and stays as written. Several statements on one case line count as a
///   body that needs its own lines.
///
/// A simple mapping spread over lines is compacted: when every body is a lone value (`.normal`,
/// `nil`, `0`, `Mode.dark`, `return .none`) on the line after its case and every joined case line
/// fits the preferred line limit, the values go back on their case lines. A body that calls
/// something isn't a mapping, so a medium switch of calls stays medium.
///
/// When it moves a body and some case is complex (three or more statements, or a statement over
/// several lines, a pick), it also puts a blank line before every case after the first: the guide
/// expands the whole switch for one complex case.
///
/// Cases inside `#if` have the directive's lines around them; such switches are left alone.
///
/// Format: Moves each body on its case line to the next line, one level in from the case, one
/// statement per line without semicolons. A body with a comment on the case line is reported but
/// not moved.
@_spi(Rules)
public final class SwitchCaseLayout: SyntaxFormatRule {
	public override class var ruleName: String { "switch-case-layout" }

	public static let summary: String = "Put every case body on the line after its case when another case's body is there or the switch separates its cases."

	public static let compactSummary: String = "Put a simple mapping's values on their case lines: `case .normal: .normal`."

	public override func visit(_ node: SourceFileSyntax) -> SourceFileSyntax {
		let collector: SwitchCaseLayoutCollector = .init(rule: self, lines: .init(node), tree: node)
		collector.walk(node)
		return isRewriting ? collector.edits.apply(to: node) : node
	}
}

private final class SwitchCaseLayoutCollector: SyntaxVisitor {
	let rule: SwitchCaseLayout
	let file: SourceLines
	let edits: LayoutEdits

	init(
		rule: SwitchCaseLayout,
		lines: SourceLines,
		tree: SourceFileSyntax
	) {
		self.rule = rule
		self.file = lines
		self.edits = .init(for: tree)
		super.init(viewMode: .sourceAccurate)
	}

	override func visit(_ node: SwitchExprSyntax) -> SyntaxVisitorContinueKind {
		var cases: [SwitchCaseSyntax] = []

		for element in node.cases {
			guard let switchCase = element.as(SwitchCaseSyntax.self) else { return .visitChildren }
			cases.append(switchCase)
		}

		let isExpanded: Bool = cases.dropFirst().contains { file.isBlank(line: file.firstLineIncludingComments(of: $0) - 1) }
		let hasBodyBelowItsCase: Bool = cases.contains { Self.bodyStartsLine($0) }
		let hasSeveralStatementsOnTheCaseLine: Bool = cases.contains { !Self.bodyStartsLine($0) && $0.statements.count > 1 }

		if !isExpanded, compactMapping(cases) { return .visitChildren }

		guard isExpanded || hasBodyBelowItsCase || hasSeveralStatementsOnTheCaseLine else { return .visitChildren }

		// A switch this rule rewrites must come out in a shape the guide accepts: one complex case
		// expands the whole switch, with a blank line before every case after the first. Complex is
		// a pick: three or more statements, or a statement over several lines.
		let rewritesSomeCase: Bool = cases.contains { !Self.bodyStartsLine($0) }
		let hasComplexCase: Bool = cases.contains { switchCase in
			switchCase.statements.count >= 3 || switchCase.statements.contains { $0.trimmedDescription.contains(where: \.isNewline) }
		}

		if rewritesSomeCase, hasComplexCase, !isExpanded {
			for switchCase in cases.dropFirst() where rule.shouldFormat(switchCase) {
				guard
					let first = switchCase.firstToken(viewMode: .sourceAccurate),
					let spaced = edits.leadingTrivia(of: first).addingBlankLine()
				else { continue }
				edits.setLeadingTrivia(spaced, of: first)
			}
		}

		for switchCase in cases where !Self.bodyStartsLine(switchCase) {
			guard
				rule.shouldFormat(switchCase),
				let first = switchCase.statements.first?.firstToken(viewMode: .sourceAccurate)
			else { continue }

			rule.diagnose("\(SwitchCaseLayout.summary)", on: first)

			let colon: TokenSyntax? = switchCase.label.lastToken(viewMode: .sourceAccurate)
			let hasComment: Bool = colon?.trailingTrivia.hasAnyComments == true
			|| switchCase.statements.dropLast().contains { $0.trailingTrivia.hasAnyComments }
			guard !hasComment, let colon else { continue }

			let caseIndentation: String = switchCase.firstToken(viewMode: .sourceAccurate)?.lineIndentation ?? ""
			let bodyIndentation: String = caseIndentation + rule.context.indentationUnit

			edits.setTrailingTrivia(colon.trailingTrivia.withoutTrailingWhitespace, of: colon)

			for statement in switchCase.statements {
				guard
					let start = statement.firstToken(viewMode: .sourceAccurate),
					let end = statement.lastToken(viewMode: .sourceAccurate)
				else { continue }

				if let indentation = start.leadingTrivia.indentationAfterLastNewline {
					// Already on its own line under the case line's statements: one level in.
					edits.setIndentation(bodyIndentation, of: start)
					edits.shiftContinuationLines(of: statement, from: indentation, to: bodyIndentation)
				} else {
					edits.setLeadingTrivia(edits.newLine(indentation: bodyIndentation), of: start)
					edits.shiftContinuationLines(of: statement, from: caseIndentation, to: bodyIndentation)
				}

				if let semicolon = statement.semicolon {
					edits.removeToken(semicolon)
					edits.setTrailingTrivia(edits.trailingTrivia(of: end).withoutTrailingWhitespace, of: end)
				}
			}
		}

		return .visitChildren
	}

	/// A simple mapping spread over lines goes back on the case lines: every body a lone value
	/// (`.normal`, `nil`, `0`, `Mode.dark`, `return .none`) on the line after its case, with no
	/// comment between, and every case line fitting the preferred line limit once joined. Returns
	/// whether the switch was such a mapping.
	private func compactMapping(_ cases: [SwitchCaseSyntax]) -> Bool {
		let measure: LineMeasure = rule.context.lineMeasure

		let joins: [(colon: TokenSyntax, body: TokenSyntax)]? = {
			var result: [(colon: TokenSyntax, body: TokenSyntax)] = []

			for switchCase in cases {
				guard
					Self.bodyStartsLine(switchCase),
					switchCase.statements.count == 1,
					let statement = switchCase.statements.first,
					Self.isValue(statement.item),
					!statement.trimmedDescription.contains(where: \.isNewline),
					let colon = switchCase.label.lastToken(viewMode: .sourceAccurate),
					let body = statement.firstToken(viewMode: .sourceAccurate),
					!colon.trailingTrivia.hasAnyComments,
					!body.leadingTrivia.hasAnyComments,
					let label = switchCase.firstToken(viewMode: .sourceAccurate)?.singleLineText(through: colon),
					measure.fits(length: label.count + 1 + statement.trimmedDescription.count, indentation: switchCase.firstToken(viewMode: .sourceAccurate)?.lineIndentation ?? "")
				else { return nil }

				result.append((colon, body))
			}

			return result.isEmpty ? nil : result
		}()

		guard let joins else { return false }

		for (switchCase, join) in zip(cases, joins) {
			guard rule.shouldFormat(switchCase) else { continue }
			rule.diagnose("\(SwitchCaseLayout.compactSummary)", on: join.body)
			edits.setTrailingTrivia(.space, of: join.colon)
			edits.setLeadingTrivia([], of: join.body)
		}

		return true
	}

	/// A literal, a name, or a member of one (`.normal`, `Mode.dark`), alone or returned.
	private static func isValue(_ item: CodeBlockItemSyntax.Item) -> Bool {
		switch item {
		case .expr(let expression):
			return isValue(expression)
		case .stmt(let statement):
			guard let returned = statement.as(ReturnStmtSyntax.self) else { return false }
			return returned.expression.map(isValue) ?? true
		case .decl:
			return false
		}
	}

	private static func isValue(_ expression: ExprSyntax) -> Bool {
		if let member = expression.as(MemberAccessExprSyntax.self) {
			return member.base.map(isValue) ?? true
		}

		return expression.is(DeclReferenceExprSyntax.self)
		|| expression.is(NilLiteralExprSyntax.self)
		|| expression.is(BooleanLiteralExprSyntax.self)
		|| expression.is(IntegerLiteralExprSyntax.self)
		|| expression.is(FloatLiteralExprSyntax.self)
		|| (expression.as(StringLiteralExprSyntax.self).map { literal in
			literal.openingQuote.tokenKind == .stringQuote && literal.segments.allSatisfy { $0.is(StringSegmentSyntax.self) }
		} ?? false)
	}

	/// Whether the case's body starts on the line after the case.
	private static func bodyStartsLine(_ switchCase: SwitchCaseSyntax) -> Bool {
		switchCase.statements.first?.firstToken(viewMode: .sourceAccurate)?.leadingTrivia.hasNewline ?? true
	}
}
