//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// A call's arguments go on one line when the call is short and light, and one per line when
/// labels or length carry weight.
///
/// Guide: argument-alignment, nested-call-hugging (swift-style calls-and-operators › Function
/// calls).
///
/// ```swift
/// someFunctionCall(0) // ✅
/// someFunctionCall(argument: 0) // ✅
/// sum(0, 1) // ✅
/// someFunctionCall(0, arg2: 0) {} // ✅ one of two arguments is unlabeled
/// someFunctionCall(arg1: 0, arg2: 0) // ❌
///
/// // ✅
/// someFunctionCall(anotherCall(
/// 	arg1: "first-argument",
/// 	arg2: "second-argument"
/// ))
/// ```
///
/// Measured, for a call whose arguments are all on the line of `(`:
/// - Two or more arguments that are all labeled, or three or more with a label, go one per line.
/// - Otherwise the line, up to `)`, must fit the preferred line limit scaled for the argument
///   count: all of it for one argument, half of it for ten or more.
/// - An argument that spans lines with more arguments after it breaks the list too.
/// A trailing closure, and a closure written as the last argument, is neither counted nor
/// measured. A call already written one argument per line stays so: the rule never joins lines.
///
/// When the only argument is a call that breaks, the outer call stays open on its line and the
/// pair closes with `))`. At most two calls open on a line: a third breaks.
///
/// Format: Gives each argument its own line one level in, and `)` its own line. A call holding a
/// comment or a multiline string literal is reported but not moved.
@_spi(Rules)
public final class ArgumentLayout: SyntaxFormatRule {
	public override class var ruleName: String { "argument-layout" }

	public static let summary: String = "Put each argument on its own line: two or more labeled arguments, three or more with a label, or a call past its line limit."

	public override func visit(_ node: SourceFileSyntax) -> SourceFileSyntax {
		let planner: ArgumentLayoutPlanner = .init(rule: self)
		planner.walk(node)

		let applier: ArgumentLayoutApplier = .init(rule: self, plans: planner.plans, tree: node)
		applier.walk(node)
		return isRewriting ? applier.edits.apply(to: node) : node
	}
}

internal enum ArgumentLayoutPlan {
	/// Leave the call as it is.
	case keep

	/// Give each argument its own line.
	case expand

	/// Stay open on the line around a lone argument call that breaks.
	case hug
}

/// Decides each call's layout from the innermost call out.
private final class ArgumentLayoutPlanner: SyntaxVisitor {
	let rule: ArgumentLayout
	var plans: [SyntaxIdentifier: ArgumentLayoutPlan] = [:]

	init(rule: ArgumentLayout) {
		self.rule = rule
		super.init(viewMode: .sourceAccurate)
	}

	override func visitPost(_ node: FunctionCallExprSyntax) {
		plans[node.id] = plan(node)
	}

	private func plan(_ node: FunctionCallExprSyntax) -> ArgumentLayoutPlan {
		guard
			rule.shouldFormat(node),
			!Self.isInsideStringInterpolation(node),
			let list = ListShape(call: node),
			!list.counted.isEmpty,
			list.isInline
		else { return .keep }

		// A lone argument that is a call: hug it when it breaks.
		// A closure written after it counts as another argument here: `), uuid: { UUID() })`.
		let lone: FunctionCallExprSyntax? = list.elements.count == 1
		? list.counted.first?.as(LabeledExprSyntax.self)?.expression.as(FunctionCallExprSyntax.self)
		: nil

		if let lone, let lonePlan = plans[lone.id], lonePlan != .keep, let loneParen = lone.leftParen {
			// Hugging a pair would put three calls on the line.
			if lonePlan == .hug { return .expand }
			return fits(list, through: loneParen) ? .hug : .expand
		}

		let count: Int = list.counted.count
		let isForced: Bool = (count >= 2 && list.labeled == count) || (count >= 3 && list.labeled >= 1)

		// A multiline argument with more arguments after it on its closing line.
		let spansLinesBeforeOthers: Bool = list.elements.dropLast().contains { $0.trimmedDescription.contains(where: \.isNewline) }

		// With other arguments around it, a call that breaks doesn't hug: the list breaks too.
		let holdsBreakingCall: Bool = list.elements.count > 1 && list.elements.contains(where: containsBreakingCall)

		if isForced || spansLinesBeforeOthers || holdsBreakingCall { return .expand }

		// Measure up to `)`, or up to a closure written last.
		let end: TokenSyntax? = list.counted.count < list.elements.count
		? list.counted.last?.lastToken(viewMode: .sourceAccurate)
		: list.rightParen

		guard let end else { return .keep }
		return fits(list, through: end) ? .keep : .expand
	}

	/// Calls in `\(…)` are part of a string's text as far as layout goes.
	private static func isInsideStringInterpolation(_ node: some SyntaxProtocol) -> Bool {
		var ancestor: Syntax? = node.parent
		while let current = ancestor {
			if current.is(ExpressionSegmentSyntax.self) { return true }
			ancestor = current.parent
		}
		return false
	}

	/// Whether a call inside the node, already planned, breaks or hugs.
	private func containsBreakingCall(_ node: Syntax) -> Bool {
		if let call = node.as(FunctionCallExprSyntax.self), let plan = plans[call.id], plan != .keep { return true }
		return node.children(viewMode: .sourceAccurate).contains(where: containsBreakingCall)
	}

	/// Whether the line, from its first token through `end`, fits the limit for the list.
	private func fits(
		_ list: ListShape,
		through end: TokenSyntax
	) -> Bool {
		guard
			let start = list.leftParen.measurementStart,
			let text = start.singleLineText(through: end)
		else { return true }

		return rule.context.lineMeasure.fits(
			length: text.count,
			indentation: list.leftParen.lineIndentation,
			elements: list.counted.count
		)
	}
}

/// Applies the plans from the outermost call in, so an inner call's lines follow where its outer
/// call moved it.
private final class ArgumentLayoutApplier: SyntaxVisitor {
	let rule: ArgumentLayout
	let plans: [SyntaxIdentifier: ArgumentLayoutPlan]
	let edits: LayoutEdits

	init(
		rule: ArgumentLayout,
		plans: [SyntaxIdentifier: ArgumentLayoutPlan],
		tree: SourceFileSyntax
	) {
		self.rule = rule
		self.plans = plans
		self.edits = .init(for: tree)
		super.init(viewMode: .sourceAccurate)
	}

	override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
		guard plans[node.id] == .expand, let list = ListShape(call: node) else { return .visitChildren }

		rule.diagnose("\(ArgumentLayout.summary)", on: list.leftParen)

		if !list.holdsUnmovableContent {
			edits.expand(list, unit: rule.context.indentationUnit)
		}

		return .visitChildren
	}
}
