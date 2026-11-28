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
/// Cases inside `#if` have the directive's lines around them; such switches are left alone.
///
/// Format: Moves each body on its case line to the next line, one level in from the case, one
/// statement per line without semicolons. A body with a comment on the case line is reported but
/// not moved.
@_spi(Rules)
public final class SwitchCaseLayout: SyntaxFormatRule {
	public override class var ruleName: String { "switch-case-layout" }

	public static let summary: String = "Put every case body on the line after its case when another case's body is there or the switch separates its cases."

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

		guard isExpanded || hasBodyBelowItsCase || hasSeveralStatementsOnTheCaseLine else { return .visitChildren }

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

	/// Whether the case's body starts on the line after the case.
	private static func bodyStartsLine(_ switchCase: SwitchCaseSyntax) -> Bool {
		switchCase.statements.first?.firstToken(viewMode: .sourceAccurate)?.leadingTrivia.hasNewline ?? true
	}
}
