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
/// someFunctionCall(arg1: 0, arg2: 0) // ⚠️ reported, left as written
///
/// // ✅
/// someFunctionCall(anotherCall(
/// 	arg1: "first-argument",
/// 	arg2: "second-argument"
/// ))
/// ```
///
/// Measured, for a call whose arguments are all on the line of `(`:
/// - Three or more arguments with a label go one per line.
/// - Two labeled arguments on one line are reported but not moved: the author judges their weight
///   and breaks them by hand, or silences the warning with `// format:disable:next argument-layout`.
///   The `inline-labeled-arguments` parameter, 1 by default, is how many labeled arguments a call
///   keeps on one line without the warning: 2 turns it off, in the configuration's
///   `ruleParameters` or for a file or region with `// format:adjust argument-layout
///   inline-labeled-arguments:2`.
/// - Otherwise the line, up to `)`, must fit the preferred line limit scaled for the argument
///   count: all of it for one argument, half of it for ten or more.
/// - An argument that spans lines with more arguments after it breaks the list too.
/// A trailing closure, and the closures written as the last arguments, are neither counted nor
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

	public static let summary: String = "Put each argument on its own line: three or more with a label, an argument spanning lines before others, or a call past its line limit."

	/// The parameter for how many labeled arguments a call keeps on one line without a warning.
	public static let inlineLabeledArgumentsKey: String = "inline-labeled-arguments"

	/// How many labeled arguments a call keeps on one line without a warning, at a node.
	internal func inlineLabeledArguments(at node: some SyntaxProtocol) -> Int {
		parameter(Self.inlineLabeledArgumentsKey, at: node).flatMap { Int($0) } ?? 1
	}

	public static let twoLabeledSummary: String = "Two labeled arguments on one line: break them one per line if they carry weight, or silence this with `// format:disable:next argument-layout`."

	public override func visit(_ node: SourceFileSyntax) -> SourceFileSyntax {
		let planner: ArgumentLayoutPlanner = .init(rule: self)
		planner.walk(node)

		let applier: ArgumentLayoutApplier = .init(rule: self, plans: planner.plans, warnings: planner.warnings, tree: node)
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

/// A call or a macro expansion with a parenthesized argument list.
private func listShape(of node: Syntax) -> ListShape? {
	if let call = node.as(FunctionCallExprSyntax.self) { return ListShape(call: call) }
	if let macro = node.as(MacroExpansionExprSyntax.self) { return ListShape(macro: macro) }
	return nil
}

/// The call or macro that is a list's only argument, written alone.
private func loneCall(in list: ListShape) -> Syntax? {
	guard
		list.elements.count == 1,
		let expression = list.counted.first?.as(LabeledExprSyntax.self)?.expression,
		expression.is(FunctionCallExprSyntax.self) || expression.is(MacroExpansionExprSyntax.self)
	else { return nil }

	return Syntax(expression)
}

/// Calls in `\(…)` are part of a string's text as far as layout goes.
private func isInsideStringInterpolation(_ node: Syntax) -> Bool {
	var ancestor: Syntax? = node.parent
	while let current = ancestor {
		if current.is(ExpressionSegmentSyntax.self) { return true }
		ancestor = current.parent
	}
	return false
}

/// Where a call is measured from: its name (`decode` in `JSONDecoder().decode(…)`, `init` in
/// `.init(…)`), or a macro's `#`. What comes before it on the line belongs to other calls.
private func nameStart(of node: Syntax) -> TokenSyntax? {
	if let macro = node.as(MacroExpansionExprSyntax.self) { return macro.pound }
	guard let call = node.as(FunctionCallExprSyntax.self) else { return node.firstToken(viewMode: .sourceAccurate) }

	var callee: ExprSyntax = call.calledExpression
	if let specialized = callee.as(GenericSpecializationExprSyntax.self) { callee = specialized.expression }

	if let member = callee.as(MemberAccessExprSyntax.self) { return member.declName.baseName }
	if let reference = callee.as(DeclReferenceExprSyntax.self) { return reference.baseName }
	return callee.firstToken(viewMode: .sourceAccurate)
}

/// The token a list is measured through: `)`, or the last counted argument when a closure follows.
private func measuredEnd(of list: ListShape) -> TokenSyntax? {
	list.counted.count < list.elements.count
	? list.counted.last?.lastToken(viewMode: .sourceAccurate)
	: list.rightParen
}

/// Makes the decisions that labels and counts settle, from the innermost call out, so a lone call
/// that breaks can be hugged. Length is decided later, from the outermost call in.
private final class ArgumentLayoutPlanner: SyntaxVisitor {
	let rule: ArgumentLayout
	var plans: [SyntaxIdentifier: ArgumentLayoutPlan] = [:]

	/// Calls with two labeled arguments, which are reported when they stay on one line.
	var warnings: Set<SyntaxIdentifier> = []

	init(rule: ArgumentLayout) {
		self.rule = rule
		super.init(viewMode: .sourceAccurate)
	}

	override func visitPost(_ node: FunctionCallExprSyntax) {
		plans[node.id] = plan(Syntax(node))
	}

	override func visitPost(_ node: MacroExpansionExprSyntax) {
		plans[node.id] = plan(Syntax(node))
	}

	private func plan(_ node: Syntax) -> ArgumentLayoutPlan {
		guard
			rule.shouldFormat(node),
			!isInsideStringInterpolation(node),
			let list = listShape(of: node),
			!list.counted.isEmpty,
			list.isInline
		else { return .keep }

		// A lone argument that is a call: hug it when it breaks. A closure written after it counts
		// as another argument here: `), uuid: { UUID() })`.
		if let lone = loneCall(in: list), let lonePlan = plans[lone.id], lonePlan != .keep {
			// Hugging a pair would put three calls on the line.
			return lonePlan == .hug ? .expand : .hug
		}

		let count: Int = list.counted.count
		let isForced: Bool = count >= 3 && list.labeled >= 1

		// Two labeled arguments on one line weigh what the author judges: reported, not moved,
		// unless the call is also past its line limit.
		if count == 2, list.labeled == 2 { warnings.insert(node.id) }

		// A multiline argument with more arguments after it on its closing line.
		// A closure among the closures at the end doesn't count: they trail together.
		let spansLinesBeforeOthers: Bool = list.counted.prefix(list.elements.count - 1).contains { $0.trimmedDescription.contains(where: \.isNewline) }

		// With other arguments around it, a call that breaks doesn't hug: the list breaks too.
		let holdsBreakingCall: Bool = list.elements.count > 1 && list.elements.contains(where: containsBreakingCall)

		return isForced || spansLinesBeforeOthers || holdsBreakingCall ? .expand : .keep
	}

	/// Whether a call inside the node, already planned, breaks or hugs.
	private func containsBreakingCall(_ node: Syntax) -> Bool {
		if let plan = plans[node.id], plan != .keep { return true }
		return node.children(viewMode: .sourceAccurate).contains(where: containsBreakingCall)
	}
}

/// Applies the plans from the outermost call in, deciding length on the way: a call that is too
/// long breaks, and the calls inside it are then measured on the lines they move to. A call whose
/// only argument is a call breaks that one instead, and hugs it, when its own part fits.
private final class ArgumentLayoutApplier: SyntaxVisitor {
	let rule: ArgumentLayout
	var plans: [SyntaxIdentifier: ArgumentLayoutPlan]
	let warnings: Set<SyntaxIdentifier>
	let edits: LayoutEdits

	init(
		rule: ArgumentLayout,
		plans: [SyntaxIdentifier: ArgumentLayoutPlan],
		warnings: Set<SyntaxIdentifier>,
		tree: SourceFileSyntax
	) {
		self.rule = rule
		self.plans = plans
		self.warnings = warnings
		self.edits = .init(for: tree)
		super.init(viewMode: .sourceAccurate)
	}

	override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
		apply(Syntax(node))
		return .visitChildren
	}

	override func visit(_ node: MacroExpansionExprSyntax) -> SyntaxVisitorContinueKind {
		apply(Syntax(node))
		return .visitChildren
	}

	private func apply(_ node: Syntax) {
		guard let list = listShape(of: node) else { return }
		var plan: ArgumentLayoutPlan = plans[node.id] ?? .keep

		if
			plan == .keep,
			rule.shouldFormat(node),
			!isInsideStringInterpolation(node),
			!list.counted.isEmpty,
			list.isInline,
			let end = measuredEnd(of: list),
			!fits(node, list, through: end)
		{
			if
				let lone = loneCall(in: list),
				plans[lone.id] ?? .keep == .keep,
				let loneList = listShape(of: lone),
				loneList.isInline,
				fits(node, list, through: loneList.leftParen)
			{
				plans[lone.id] = .expand
			} else {
				plan = .expand
			}
		}

		if plan == .keep, warnings.contains(node.id), list.isInline, rule.inlineLabeledArguments(at: node) < 2 {
			rule.diagnose("\(ArgumentLayout.twoLabeledSummary)", on: list.leftParen)
		}

		guard plan == .expand else { return }

		rule.diagnose("\(ArgumentLayout.summary)", on: list.leftParen)

		if !list.holdsUnmovableContent {
			edits.expand(list, unit: rule.context.indentationUnit)
		}
	}

	/// Whether the call, from its name through `end`, fits the limit for its argument count, and
	/// its whole line, as earlier breaks left it, fits the global limit.
	private func fits(
		_ node: Syntax,
		_ list: ListShape,
		through end: TokenSyntax
	) -> Bool {
		guard
			let start = nameStart(of: node),
			let text = start.singleLineText(through: end)
		else { return true }

		let measure: LineMeasure = rule.context.lineMeasure
		let line: (text: String, indentation: String)? = edits.lineText(of: start, through: end)

		return measure.fits(
			localLength: text.count,
			lineLength: line?.text.count ?? text.count,
			indentation: line?.indentation ?? "",
			elements: list.counted.count
		)
	}
}
