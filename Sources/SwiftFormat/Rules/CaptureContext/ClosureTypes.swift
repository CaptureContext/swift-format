//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// A short closure type stays on one line. A long one keeps its attributes in front of the
/// parameter list, gives each parameter its own line, and closes the list before the effects and
/// the arrow; a tuple result wraps the same way.
///
/// Guide: closure-types (swift-style declarations › Closure types).
///
/// ```swift
/// // ❌
/// operation: @escaping @Sendable @MainActor (Store<State, Action>, ObservationContext, AnyCancellable?) async -> Void
///
/// // ✅
/// operation: @escaping @Sendable @MainActor (
/// 	Store<State, Action>,
/// 	ObservationContext,
/// 	AnyCancellable?
/// ) async -> Void
/// ```
///
/// - Attributes, the parameter list, the effects, the arrow and the result go on one line when
///   that puts the whole type on one line: line breaks between them are removed, unless a comment
///   sits there.
/// - The parameter list goes one element per line when the type's line doesn't fit the preferred
///   line limit, or when it is wrapped only in part (`)` on the last parameter's line, parameters
///   aligned under `(`).
/// - A tuple result does the same, measured on the line that closes the parameters.
/// A list written one element per line stays so; a thrown type's parentheses are left alone. The
/// rule runs after `function-declarations` and `argument-layout`, so it measures the lines they
/// leave.
///
/// Format: Removes the line breaks and gives each element its own line one level in, and `)` its
/// own line. A list holding a comment is reported but not moved.
@_spi(Rules)
public final class ClosureTypes: SyntaxFormatRule {
	public override class var ruleName: String { "closure-types" }

	public static let summary: String = "Keep the attributes, parameter list, effects and result together, and give each parameter of a long closure type its own line."

	public override func visit(_ node: SourceFileSyntax) -> SourceFileSyntax {
		let collector: ClosureTypesCollector = .init(rule: self, tree: node)
		collector.walk(node)
		return isRewriting ? collector.edits.apply(to: node) : node
	}
}

private final class ClosureTypesCollector: SyntaxVisitor {
	let rule: ClosureTypes
	let edits: LayoutEdits

	init(rule: ClosureTypes, tree: SourceFileSyntax) {
		self.rule = rule
		self.edits = .init(for: tree)
		super.init(viewMode: .sourceAccurate)
	}

	override func visit(_ node: FunctionTypeSyntax) -> SyntaxVisitorContinueKind {
		guard rule.shouldFormat(node) else { return .visitChildren }

		var changed: Bool = false
		let whole: Syntax = node.parent?.as(AttributedTypeSyntax.self).map(Syntax.init) ?? Syntax(node)

		// 1. Joins, when they put the whole type on one line.
		let gaps: [(TokenSyntax, TokenSyntax)] = Self.gaps(of: node, in: whole)
		let breaks: [(TokenSyntax, TokenSyntax)] = gaps.filter { previous, next in
			previous.trailingTrivia.hasNewline || next.leadingTrivia.hasNewline
		}
		if !breaks.isEmpty, Self.newlineCount(in: whole) == breaks.count {
			guard !breaks.contains(where: { $0.trailingTrivia.hasAnyComments || $1.leadingTrivia.hasAnyComments }) else {
				rule.diagnose("\(ClosureTypes.summary)", on: whole.firstToken(viewMode: .sourceAccurate) ?? node.leftParen)
				return .visitChildren
			}
			for (previous, next) in breaks {
				edits.setTrailingTrivia(.space, of: previous)
				edits.setLeadingTrivia([], of: next)
			}
			changed = true
		}

		// 2. The parameter list.
		let parameters: ListShape = .init(leftParen: node.leftParen, elements: node.parameters.map(Syntax.init), rightParen: node.rightParen)
		if needsExpanding(parameters, measuredThrough: node.lastToken(viewMode: .sourceAccurate) ?? node.rightParen) {
			guard !parameters.holdsUnmovableContent else {
				rule.diagnose("\(ClosureTypes.summary)", on: node.leftParen)
				return .visitChildren
			}
			edits.expand(parameters, unit: rule.context.indentationUnit)
			changed = true
		}

		// 3. A tuple result.
		if let tuple = node.returnClause.type.as(TupleTypeSyntax.self), tuple.elements.count > 1 {
			let result: ListShape = .init(leftParen: tuple.leftParen, elements: tuple.elements.map(Syntax.init), rightParen: tuple.rightParen)
			if needsExpanding(result, measuredThrough: tuple.rightParen), !result.holdsUnmovableContent {
				edits.expand(result, unit: rule.context.indentationUnit)
				changed = true
			}
		}

		if changed {
			rule.diagnose("\(ClosureTypes.summary)", on: whole.firstToken(viewMode: .sourceAccurate) ?? node.leftParen)
		}
		return .visitChildren
	}

	/// A list wrapped in part, or on one line that doesn't fit.
	private func needsExpanding(
		_ list: ListShape,
		measuredThrough end: TokenSyntax
	) -> Bool {
		guard !list.elements.isEmpty else { return false }
		if list.isExpanded { return false }

		let elementsStartLines: Bool = list.elements.contains { element in
			guard let first = element.firstToken(viewMode: .sourceAccurate) else { return false }
			return edits.leadingTrivia(of: first).hasNewline
		}
		if elementsStartLines || edits.leadingTrivia(of: list.rightParen).hasNewline { return true }

		let line: (text: String, indentation: String)? = edits.lineText(of: list.leftParen, through: end)
			?? edits.lineText(of: list.leftParen, through: list.rightParen)
		guard let line else { return false }
		return !rule.context.lineMeasure.fits(length: line.text.count, indentation: line.indentation)
	}

	/// The places a line break may be removed: between attributes and specifiers, before `(`,
	/// after `)`, between the effects and around the arrow.
	private static func gaps(
		of node: FunctionTypeSyntax,
		in whole: Syntax
	) -> [(TokenSyntax, TokenSyntax)] {
		var tokens: [TokenSyntax] = []

		if let attributed = whole.as(AttributedTypeSyntax.self) {
			for specifier in attributed.specifiers {
				if let last = specifier.lastToken(viewMode: .sourceAccurate) { tokens.append(last) }
			}
			for attribute in attributed.attributes {
				if let last = attribute.lastToken(viewMode: .sourceAccurate) { tokens.append(last) }
			}
		}

		tokens.append(node.rightParen)
		if let effects = node.effectSpecifiers {
			for token in effects.tokens(viewMode: .sourceAccurate) { tokens.append(token) }
		}
		tokens.append(node.returnClause.arrow)

		return tokens.compactMap { token in
			token.nextToken(viewMode: .sourceAccurate).map { (token, $0) }
		}
	}

	private static func newlineCount(in node: Syntax) -> Int {
		var count: Int = 0
		var first: Bool = true
		for token in node.tokens(viewMode: .sourceAccurate) {
			if !first, token.leadingTrivia.hasNewline { count += 1 }
			first = false
		}
		// Line breaks in trailing trivia are counted through the next token's leading trivia
		// only when it has one; a break written in trailing trivia counts on its own.
		for token in node.tokens(viewMode: .sourceAccurate) where token.trailingTrivia.hasNewline {
			if token.id != node.lastToken(viewMode: .sourceAccurate)?.id { count += 1 }
		}
		return count
	}
}
