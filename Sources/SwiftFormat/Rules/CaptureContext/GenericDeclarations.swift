//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
//===----------------------------------------------------------------------===//

import SwiftParser
import SwiftSyntax

/// A short list of plain generic parameters stays on one line; a longer one gets a line per
/// parameter.
///
/// Guide: generic-declarations (swift-style declarations › Functions).
///
/// ```swift
/// internal func pipe<A, B, C>( // ✅
/// internal func zip<Arg1, Arg2>( // ✅
///
/// // ❌
/// internal final class MyComplexCustomView<ComplexCustomDelegate, ComplexCustomDataSource, Content> {}
///
/// // ✅
/// internal final class MyComplexCustomView<
/// 	ComplexCustomDelegate,
/// 	ComplexCustomDataSource,
/// 	Content
/// > {}
/// ```
///
/// Measured, for a list of plain names (no constraints) written on the line of `<`: the number of
/// names plus the longest name's length, at most 8 (`<A, B, C>` is 4, `<Arg1, Arg2>` 6,
/// `<Upstream, Downstream>` 12), and the line through `>` fitting the preferred line limit. A list
/// that passes stays as the author wrote it, on one line or one name per line. A list with a
/// constraint is left alone.
///
/// Constraints: a simple one (`<Arg: Equatable>`) stays in the list. When a constraint in the list
/// is a composition (`<Arg: Equatable & Sendable>`), or the declaration also has a `where`
/// clause, every constraint in the list moves to the `where` clause, one per line, with `{` on a
/// line of its own. For functions and initializers; parameter packs are left alone.
///
/// Format: Gives each name its own line one level in, and `>` its own line. Moves the
/// constraints, which declares the same generic signature.
@_spi(Rules)
public final class GenericDeclarations: SyntaxFormatRule {
	public override class var ruleName: String { "generic-declarations" }

	public static let summary: String = "Put each generic parameter on its own line: the list is too long for one line."

	/// The most a one-line list may measure: the number of names plus the longest name's length.
	public static let inlineMeasure: Int = 8

	public static let constraintsSummary: String = "Move every constraint to the `where` clause, one per line, when one is complex or a `where` clause exists."

	public override func visit(_ node: SourceFileSyntax) -> SourceFileSyntax {
		let mover: ConstraintMoveCollector = .init(rule: self)
		mover.walk(node)

		var tree: SourceFileSyntax = node
		if isRewriting, !mover.moves.isEmpty {
			tree = ConstraintMover(moves: mover.moves, unit: context.indentationUnit).visit(node)
		}

		let collector: GenericDeclarationsCollector = .init(rule: self, tree: tree)
		collector.walk(tree)
		return isRewriting ? collector.edits.apply(to: tree) : tree
	}

	/// Whether the list's constraints move to the `where` clause.
	internal static func constraintsMove(
		_ clause: GenericParameterClauseSyntax,
		where whereClause: GenericWhereClauseSyntax?
	) -> Bool {
		let constrained: [GenericParameterSyntax] = clause.parameters.filter { $0.inheritedType != nil }
		guard
			!constrained.isEmpty,
			clause.parameters.allSatisfy({ $0.specifier == nil }),
			clause.genericWhereClause == nil
		else { return false }

		return whereClause != nil || constrained.contains { $0.inheritedType?.is(CompositionTypeSyntax.self) == true }
	}

	/// The number of names plus the longest name's length, for a list of plain names; nil when a
	/// parameter has a constraint.
	public static func measure(_ clause: GenericParameterClauseSyntax) -> Int? {
		guard clause.parameters.allSatisfy({ $0.inheritedType == nil }) else { return nil }
		let longest: Int = clause.parameters.map(\.name.text.count).max() ?? 0
		return clause.parameters.count + longest
	}
}

private final class GenericDeclarationsCollector: SyntaxVisitor {
	let rule: GenericDeclarations
	let edits: LayoutEdits

	init(rule: GenericDeclarations, tree: SourceFileSyntax) {
		self.rule = rule
		self.edits = .init(for: tree)
		super.init(viewMode: .sourceAccurate)
	}

	override func visit(_ node: GenericParameterClauseSyntax) -> SyntaxVisitorContinueKind {
		let list: ListShape = .init(genericClause: node)

		guard
			rule.shouldFormat(node),
			list.isInline,
			let measure = GenericDeclarations.measure(node)
		else { return .visitChildren }

		let fits: Bool = {
			guard let text = node.leftAngle.firstTokenOnLine.singleLineText(through: node.rightAngle) else { return true }
			return rule.context.lineMeasure.fits(length: text.count, indentation: node.leftAngle.lineIndentation)
		}()

		guard measure > GenericDeclarations.inlineMeasure || !fits else { return .visitChildren }

		rule.diagnose("\(GenericDeclarations.summary)", on: node.leftAngle)

		if !list.holdsUnmovableContent {
			edits.expand(list, unit: rule.context.indentationUnit)
		}

		return .visitChildren
	}
}

/// Declarations whose list constraints move.
private final class ConstraintMoveCollector: SyntaxVisitor {
	let rule: GenericDeclarations
	var moves: Set<SyntaxIdentifier> = []

	init(rule: GenericDeclarations) {
		self.rule = rule
		super.init(viewMode: .sourceAccurate)
	}

	override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
		check(node, node.genericParameterClause, node.genericWhereClause, body: node.body)
		return .visitChildren
	}

	override func visit(_ node: InitializerDeclSyntax) -> SyntaxVisitorContinueKind {
		check(node, node.genericParameterClause, node.genericWhereClause, body: node.body)
		return .visitChildren
	}

	private func check(
		_ node: some DeclSyntaxProtocol,
		_ clause: GenericParameterClauseSyntax?,
		_ whereClause: GenericWhereClauseSyntax?,
		body: CodeBlockSyntax?
	) {
		guard
			rule.shouldFormat(node),
			let clause,
			body != nil,
			GenericDeclarations.constraintsMove(clause, where: whereClause)
		else { return }

		rule.diagnose("\(GenericDeclarations.constraintsSummary)", on: clause.leftAngle)
		if !clause.parameters.contains(where: { $0.trailingTrivia.hasAnyComments || $0.leadingTrivia.hasAnyComments }) {
			moves.insert(node.id)
		}
	}
}

/// Moves list constraints to a `where` clause laid out one requirement per line.
private final class ConstraintMover: SyntaxRewriter {
	let moves: Set<SyntaxIdentifier>
	let unit: String

	init(moves: Set<SyntaxIdentifier>, unit: String) {
		self.moves = moves
		self.unit = unit
		super.init(viewMode: .sourceAccurate)
	}

	override func visit(_ node: FunctionDeclSyntax) -> DeclSyntax {
		let indentation: String = node.firstToken(viewMode: .sourceAccurate)?.lineIndentation ?? ""
		guard moves.contains(node.id), var result = super.visit(node).as(FunctionDeclSyntax.self), let clause = result.genericParameterClause, let body = result.body else { return super.visit(node) }

		guard let moved = move(clause, result.genericWhereClause, indentation: indentation) else { return DeclSyntax(result) }
		result.genericParameterClause = moved.clause
		result.signature = result.signature.with(\.trailingTrivia, .space)
		result.genericWhereClause = moved.whereClause
		result.body = body.with(\.leftBrace, body.leftBrace.with(\.leadingTrivia, .newline + Trivia(indentation: indentation)))
		return DeclSyntax(result)
	}

	override func visit(_ node: InitializerDeclSyntax) -> DeclSyntax {
		let indentation: String = node.firstToken(viewMode: .sourceAccurate)?.lineIndentation ?? ""
		guard moves.contains(node.id), var result = super.visit(node).as(InitializerDeclSyntax.self), let clause = result.genericParameterClause, let body = result.body else { return super.visit(node) }

		guard let moved = move(clause, result.genericWhereClause, indentation: indentation) else { return DeclSyntax(result) }
		result.genericParameterClause = moved.clause
		result.signature = result.signature.with(\.trailingTrivia, .space)
		result.genericWhereClause = moved.whereClause
		result.body = body.with(\.leftBrace, body.leftBrace.with(\.leadingTrivia, .newline + Trivia(indentation: indentation)))
		return DeclSyntax(result)
	}

	private func move(
		_ clause: GenericParameterClauseSyntax,
		_ existing: GenericWhereClauseSyntax?,
		indentation: String
	) -> (clause: GenericParameterClauseSyntax, whereClause: GenericWhereClauseSyntax)? {
		var requirements: [String] = clause.parameters.compactMap { parameter in
			parameter.inheritedType.map { "\(parameter.name.text): \($0.trimmedDescription)" }
		}
		requirements += existing?.requirements.map { $0.requirement.trimmedDescription } ?? []

		let inner: String = indentation + unit
		let text: String = "func f() where\n" + requirements.map { inner + $0 }.joined(separator: ",\n") + "\n" + indentation + "{}"
		let parsed: SourceFileSyntax = Parser.parse(source: text)
		guard
			let function = parsed.statements.first?.item.as(FunctionDeclSyntax.self),
			var whereClause = function.genericWhereClause,
			!function.hasError
		else { return nil }

		whereClause.leadingTrivia = []
		whereClause.trailingTrivia = []

		let parameters: [GenericParameterSyntax] = clause.parameters.map { parameter in
			var result: GenericParameterSyntax = parameter
			result.colon = nil
			result.inheritedType = nil
			result.name = result.name.with(\.trailingTrivia, [])
			return result
		}
		return (clause.with(\.parameters, GenericParameterListSyntax(parameters)), whereClause)
	}
}
