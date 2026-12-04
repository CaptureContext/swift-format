//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// A closure that is a call's last argument goes after the parentheses; several closures at the
/// end all trail, the first without its label and the rest with theirs.
///
/// Guide: trailing-closures (swift-style calls-and-operators › Calls).
///
/// ```swift
/// // ❌
/// run(after: 2, perform: {
/// 	work()
/// })
/// withAnimation(duration: .seconds(1), body: {
/// 	text = "\(count + 1)"
/// }, completion: {
/// 	print("animation finished")
/// })
///
/// // ✅
/// run(after: 2) {
/// 	work()
/// }
/// withAnimation(duration: .seconds(1)) {
/// 	text = "\(count + 1)"
/// } completion: {
/// 	print("animation finished")
/// }
/// ```
///
/// Closures stay inside the parentheses in the condition of `if`, `guard`, `while` and
/// `repeat`, the sequence of `for … in` and the subject of `switch`, where trailing braces read as
/// the statement's body; when a non-closure argument follows them; and in a call written one
/// argument per line, for one-line closures with labels (`uniquingKeysWith: { first, _ in
/// first }`) and for several labeled closure arguments in a row (`extract: { … }, embed: { … }`),
/// whatever their length. A call's only closure keeps its label when the label names an event, `on` and a
/// capitalized word (`ChildFeature(onFinished: { … })`). A function reference
/// (`child: ToolbarFeature.init`) is not a closure.
///
/// Moving the first closure out drops its label, and an unlabeled trailing closure can bind to an
/// earlier defaulted closure parameter than the label named: with `f(onStart: (() -> Void)? = nil,
/// onEnd: (() -> Void)? = nil)`, `f(onEnd: {})` and `f {}` call different things. That can't be
/// seen from syntax, so:
/// - Format: moves the closures when the first one has no label, so nothing is lost. A first
///   closure with a label moves only with the `move-labeled-closures` parameter set to `true`
///   (`// format:adjust trailing-closures move-labeled-closures:true`, or `ruleParameters`).
/// - `autofix:false` (see `Autofix`) keeps every move a warning.
/// - Lint: reports the rest: a labeled first closure, only the last of several closures trailing
///   (the label the trailing one needs isn't written anywhere), a later closure without a label, a
///   trailing closure in a condition, and a closure whose lines would need re-indenting or that
///   holds a comment between the closures.
@_spi(Rules)
public final class TrailingClosures: SyntaxFormatRule {
	public override class var ruleName: String { "trailing-closures" }

	public static let summary: String = "Pass the last closure after the parentheses, as a trailing closure."

	public static let labeledSummary: String = "Pass the last closure after the parentheses. Moving it drops its label, which can change the parameter it binds to: move it by hand, or set `move-labeled-closures:true`."

	public static let mixedSummary: String = "Trail every closure at the end: the first without its label, each later one with its own (`} completion: {`)."

	public static let conditionSummary: String = "Keep a closure in a condition inside the parentheses, with its label: its braces read as the statement's body."

	/// The parameter that lets a labeled first closure move.
	public static let moveLabeledKey: String = "move-labeled-closures"

	public override func visit(_ node: SourceFileSyntax) -> SourceFileSyntax {
		let collector: TrailingClosuresCollector = .init(rule: self)
		collector.walk(node)
		guard isRewriting, !collector.moves.isEmpty else { return node }
		return TrailingClosuresRewriter(moves: collector.moves).visit(node)
	}

	/// A label that names an event: `on` and a capitalized word, such as `onFinished`.
	internal static func isEventLabel(_ label: String) -> Bool {
		guard label.hasPrefix("on"), let next = label.dropFirst(2).first else { return false }
		return next.isUppercase
	}

	/// Whether the call sits where Swift reads `{` after it as a statement's body: in a condition,
	/// a `for … in` sequence or a `switch` subject, outside any parentheses, brackets or closure.
	internal static func isInStatementHeader(_ node: some SyntaxProtocol) -> Bool {
		var child: Syntax = Syntax(node)

		while let parent = child.parent {
			if parent.is(LabeledExprListSyntax.self)
				|| parent.is(ArrayElementListSyntax.self)
				|| parent.is(DictionaryElementListSyntax.self)
				|| parent.is(ClosureExprSyntax.self)
				|| parent.is(CodeBlockSyntax.self)
				|| parent.is(SubscriptCallExprSyntax.self) && parent.as(SubscriptCallExprSyntax.self)?.calledExpression.id != child.id
			{
				return false
			}

			if parent.is(ConditionElementSyntax.self) { return true }
			// A `catch` pattern or its `where` clause: `{` there opens the clause's body.
			if parent.is(CatchItemSyntax.self) { return true }
			if let loop = parent.as(ForStmtSyntax.self) { return loop.sequence.id == child.id || loop.whereClause?.id == child.id }
			if let switchExpression = parent.as(SwitchExprSyntax.self) { return switchExpression.subject.id == child.id }
			if let repeatLoop = parent.as(RepeatStmtSyntax.self) { return repeatLoop.condition.id == child.id }
			if parent.is(CodeBlockItemSyntax.self) || parent.is(MemberBlockItemSyntax.self) { return false }

			child = parent
		}

		return false
	}
}

/// How a call's closures leave its parentheses: `count` closures at the end of the list.
private struct TrailingClosureMove {
	let count: Int
}

private final class TrailingClosuresCollector: SyntaxVisitor {
	let rule: TrailingClosures
	var moves: [SyntaxIdentifier: TrailingClosureMove] = [:]

	init(rule: TrailingClosures) {
		self.rule = rule
		super.init(viewMode: .sourceAccurate)
	}

	override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
		guard rule.shouldFormat(node) else { return .visitChildren }

		let arguments: [LabeledExprSyntax] = Array(node.arguments)
		let closures: [LabeledExprSyntax] = Array(arguments.reversed().prefix { $0.expression.is(ClosureExprSyntax.self) }.reversed())
		let inHeader: Bool = TrailingClosures.isInStatementHeader(node)

		if inHeader {
			if let trailing = node.trailingClosure {
				rule.diagnose("\(TrailingClosures.conditionSummary)", on: trailing.leftBrace)
			}
			return .visitChildren
		}

		guard
			let first = closures.first,
			let leftParen = node.leftParen,
			node.rightParen != nil
		else { return .visitChildren }

		// Labeled closures in a call written one argument per line: a one-line closure whose label
		// explains it, `uniquingKeysWith: { first, _ in first }`, or several closure arguments in a
		// row, each named by its label, `extract: { … }, embed: { … }`, however long they are.
		if
			let shape = ListShape(call: node),
			shape.isExpanded,
			arguments.count > 1,
			closures.allSatisfy({ $0.label != nil }),
			closures.count > 1 || !first.expression.trimmedDescription.contains(where: \.isNewline)
		{
			return .visitChildren
		}

		// A callback named after its event, a call's only closure: `ChildFeature(onFinished: { … })`.
		// The label says when it runs; a trailing closure would read as the call's body.
		if closures.count == 1, let label = first.label?.text, TrailingClosures.isEventLabel(label) {
			return .visitChildren
		}

		let anchor: TokenSyntax = first.expression.firstToken(viewMode: .sourceAccurate) ?? leftParen

		// Only the last closures trailing: the trailing one's label isn't written anywhere.
		if node.trailingClosure != nil {
			rule.diagnose("\(TrailingClosures.mixedSummary)", on: anchor)
			return .visitChildren
		}

		let laterAreLabeled: Bool = closures.dropFirst().allSatisfy { $0.label != nil }
		let mayDropLabel: Bool = first.label == nil
			|| rule.parameter(TrailingClosures.moveLabeledKey, at: node) == "true"

		guard laterAreLabeled, mayDropLabel, Self.movesCleanly(closures, of: node, leftParen: leftParen) else {
			let message: String = laterAreLabeled && !mayDropLabel
				? TrailingClosures.labeledSummary
				: closures.count > 1 ? TrailingClosures.mixedSummary : TrailingClosures.summary
			rule.diagnose("\(message)", on: anchor)
			return .visitChildren
		}

		rule.diagnose("\(closures.count > 1 ? TrailingClosures.mixedSummary : TrailingClosures.summary)", on: anchor)
		if rule.autofixes(at: node) {
			moves[node.id] = .init(count: closures.count)
		}
		return .visitChildren
	}

	/// Whether the closures keep their indentation after the move, and no comment sits between
	/// them: each is on one line, or opens on a line indented like the call's `(` and closes at
	/// that indentation.
	private static func movesCleanly(
		_ closures: [LabeledExprSyntax],
		of call: FunctionCallExprSyntax,
		leftParen: TokenSyntax
	) -> Bool {
		let indentation: String = leftParen.lineIndentation

		for (index, argument) in closures.enumerated() {
			guard let closure = argument.expression.as(ClosureExprSyntax.self) else { return false }

			let between: [Trivia] = [
				argument.leadingTrivia,
				argument.colon?.trailingTrivia ?? [],
				closure.rightBrace.trailingTrivia,
				argument.trailingComma?.trailingTrivia ?? [],
				argument.trailingComma?.leadingTrivia ?? [],
			]
			if between.contains(where: \.hasAnyComments) { return false }

			// A later closure's label goes on the line that closes the one before.
			if index > 0, argument.leadingTrivia.hasNewline { return false }

			if closure.trimmedDescription.contains(where: \.isNewline) {
				guard
					closure.leftBrace.lineIndentation == indentation,
					closure.rightBrace.leadingTrivia.indentationAfterLastNewline == indentation
				else { return false }
			} else if argument.leadingTrivia.hasNewline, closures.count > 1 {
				// A one-line closure on its own line moves up to the `)` line: fine only alone.
				return false
			}
		}

		if call.rightParen?.leadingTrivia.hasAnyComments == true { return false }
		return true
	}
}

private final class TrailingClosuresRewriter: SyntaxRewriter {
	let moves: [SyntaxIdentifier: TrailingClosureMove]

	init(moves: [SyntaxIdentifier: TrailingClosureMove]) {
		self.moves = moves
		super.init(viewMode: .sourceAccurate)
	}

	override func visit(_ node: FunctionCallExprSyntax) -> ExprSyntax {
		let move: TrailingClosureMove? = moves[node.id]
		let visited: ExprSyntax = super.visit(node)
		guard let move, var call = visited.as(FunctionCallExprSyntax.self), let rightParen = call.rightParen else { return visited }

		let arguments: [LabeledExprSyntax] = Array(call.arguments)
		let kept: [LabeledExprSyntax] = Array(arguments.dropLast(move.count))
		let moved: [LabeledExprSyntax] = Array(arguments.suffix(move.count))
		let closures: [ClosureExprSyntax] = moved.compactMap { $0.expression.as(ClosureExprSyntax.self) }
		guard closures.count == moved.count, var first = closures.first else { return visited }

		// The arguments that stay, the last without its comma.
		var remaining: [LabeledExprSyntax] = kept
		if var last = remaining.popLast() {
			last.trailingComma = nil
			last.trailingTrivia = last.trailingTrivia.withoutTrailingSpaces()
			remaining.append(last)
		}

		let after: Trivia = rightParen.trailingTrivia
		first.leadingTrivia = .space
		first.trailingTrivia = moved.count == 1 ? after : []

		if remaining.isEmpty {
			// `f(perform: { … })` → `f { … }`.
			call.leftParen = nil
			call.rightParen = nil
			call.calledExpression = call.calledExpression.with(\.trailingTrivia, [])
		} else {
			call.rightParen = rightParen.with(\.trailingTrivia, [])
		}

		call.arguments = LabeledExprListSyntax(remaining)
		call.trailingClosure = first

		var additional: [MultipleTrailingClosureElementSyntax] = []
		for (index, argument) in moved.enumerated().dropFirst() {
			guard let label = argument.label else { return visited }
			var closure: ClosureExprSyntax = closures[index]
			closure.leadingTrivia = []
			closure.trailingTrivia = index == moved.count - 1 ? after : []
			additional.append(.init(
				label: label.with(\.leadingTrivia, .space).with(\.trailingTrivia, []),
				colon: .colonToken(trailingTrivia: .space),
				closure: closure
			))
		}
		call.additionalTrailingClosures = MultipleTrailingClosureElementListSyntax(additional)

		return ExprSyntax(call)
	}
}
