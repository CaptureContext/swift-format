//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// A call whose only argument is a broken call opens both on one line.
///
/// Guide: nested-call-hugging (swift-style calls-and-operators › Function calls).
///
/// ```swift
/// // ❌
/// SomeView(
/// 	Store(
/// 		initialState: SomeFeature.State(),
/// 		reducer: SomeFeature.init
/// 	)
/// )
///
/// // ✅
/// SomeView(Store(
/// 	initialState: SomeFeature.State(),
/// 	reducer: SomeFeature.init
/// ))
///
/// // ❌ three calls open on one line
/// await send(.event(.loginResponse(
/// 	Result { try await apiClient.login() }
/// )))
/// ```
///
/// Only when the inner call is the outer call's single argument, a trailing closure aside, and at
/// most two calls on a line: in a chain of lone calls, the innermost pair hugs and the calls
/// around it stay wrapped (`await send(⏎.event(.loginResponse(⏎…⏎))⏎)`).
///
/// Format: Joins the inner call onto the outer call's line, moves the inner call's lines one level
/// out and closes the pair with `))`. A call holding a comment or a multiline string literal is
/// reported but not moved. Three calls open on one line are reported, not moved.
@_spi(Rules)
public final class NestedCallHugging: SyntaxFormatRule {
	public override class var ruleName: String { "nested-call-hugging" }

	public static let summary: String = "Open a lone nested call on the outer call's line: `outer(inner(`, closing with `))`."

	public static let threeCallsSummary: String = "At most two calls open on one line: wrap the outer one."

	public override func visit(_ node: SourceFileSyntax) -> SourceFileSyntax {
		let collector: NestedCallHuggingCollector = .init(rule: self, tree: node)
		collector.walk(node)
		return isRewriting ? collector.edits.apply(to: node) : node
	}
}

private final class NestedCallHuggingCollector: SyntaxVisitor {
	let rule: NestedCallHugging
	let edits: LayoutEdits

	/// Calls that hug their lone argument call, as written or as these edits leave them.
	var hugging: Set<SyntaxIdentifier> = []

	init(rule: NestedCallHugging, tree: SourceFileSyntax) {
		self.rule = rule
		self.edits = .init(for: tree)
		super.init(viewMode: .sourceAccurate)
	}

	// Post-order: the innermost pair hugs first, so the call around it knows it can't.
	override func visitPost(_ node: FunctionCallExprSyntax) {
		guard
			let list = ListShape(call: node),
			list.counted.count == 1,
			list.elements.count == 1,
			let argument = list.counted.first?.as(LabeledExprSyntax.self),
			argument.trailingComma == nil,
			let lone = argument.expression.as(FunctionCallExprSyntax.self),
			lone.trailingClosure == nil,
			let inner = ListShape(call: lone),
			Self.spansLines(inner)
		else { return }

		let opensOnSameLine: Bool = !argument.leadingTrivia.hasNewline
		let closesTogether: Bool = !list.rightParen.leadingTrivia.hasNewline

		if opensOnSameLine {
			guard closesTogether else { return }
			hugging.insert(node.id)

			// A hug around a call that hugs: three calls open on one line.
			if hugging.contains(lone.id), rule.shouldFormat(node) {
				rule.diagnose("\(NestedCallHugging.threeCallsSummary)", on: list.leftParen)
			}
			return
		}

		guard
			list.isExpanded,
			inner.isExpanded,
			!hugging.contains(lone.id),
			rule.shouldFormat(node)
		else { return }

		hugging.insert(node.id)
		rule.diagnose("\(NestedCallHugging.summary)", on: list.leftParen)

		guard !list.holdsUnmovableContent else { return }

		let outerIndentation: String = list.leftParen.lineIndentation
		guard
			let innerFirst = lone.firstToken(viewMode: .sourceAccurate),
			let innerIndentation = innerFirst.leadingTrivia.indentationAfterLastNewline
		else { return }

		edits.setTrailingTrivia(list.leftParen.trailingTrivia.withoutTrailingWhitespace, of: list.leftParen)
		edits.setLeadingTrivia([], of: innerFirst)
		edits.shiftContinuationLines(of: lone, from: innerIndentation, to: outerIndentation)
		edits.setTrailingTrivia(inner.rightParen.trailingTrivia.withoutTrailingWhitespace, of: inner.rightParen)
		edits.setLeadingTrivia([], of: list.rightParen)
	}

	/// Whether the list, from `(` to `)`, is on more than one line.
	private static func spansLines(_ list: ListShape) -> Bool {
		var token: TokenSyntax = list.leftParen
		while token.id != list.rightParen.id {
			if token.trailingTrivia.hasNewline { return true }
			guard let next = token.nextToken(viewMode: .sourceAccurate) else { return false }
			if next.leadingTrivia.hasNewline { return true }
			token = next
		}
		return false
	}
}
