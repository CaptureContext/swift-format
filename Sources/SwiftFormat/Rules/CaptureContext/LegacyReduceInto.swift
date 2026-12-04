//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format. Ported from the arx-browser StyleChecker.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// Don't use the Composable Architecture 1.x API; write features with `@Feature`, `Update` or
/// `Pullback` and `store.addTask`.
///
/// Guide: tca-no-1x-api, "No 1.x API" (swift-composable-architecture). Project-specific, so
/// opt-in. The rule keeps its first name, from when it only reported `reduce(into:action:)`.
///
/// Reported, each with its 2.0 replacement:
///
/// - the `@Reducer`, `@ObservableState` and `@Presents` attributes;
/// - the `ReducerOf`, `Effect`, `PresentationAction` and `ObservationAction` types;
/// - `Reduce`, `BindingReducer` and `CombineReducers`;
/// - `.run { send in … }`, `.cancellable(id:)`, `.cancel(id:)` and `.cached()`;
/// - `Scope`, `ifLet`, `ifCaseLet` and `forEach` with `state:` and `action:` arguments;
/// - a `reduce(into:action:)` implementation.
///
/// `legacy-view-store` reports `ViewStore` and `WithViewStore`.
///
/// Lint: Reports each use; the migration is the author's.
@_spi(Rules)
public final class LegacyReduceInto: SyntaxLintRule {
	public override class var ruleName: String { "legacy-reduce-into" }

	public override class var isOptIn: Bool { true }

	public static let summary: String = "Don't use the 1.x API; write features with `@Feature`, `Update` or `Pullback` and `store.addTask`."

	/// Attributes and their 2.0 replacements.
	internal static let attributes: [String: String] = [
		"Reducer": "`@Feature`",
		"ObservableState": "`@ValueObservable`",
		"Presents": "a plain optional and `ifLet(\\.child)`",
	]

	/// Type names and their 2.0 replacements.
	internal static let types: [String: String] = [
		"ReducerOf": "`some Feature`",
		"Effect": "`store.addTask` in a handler that returns nothing",
		"PresentationAction": "a plain optional and `ifLet(\\.child)`",
		"ObservationAction": "`onMount`",
	]

	/// Called names and their 2.0 replacements.
	internal static let calls: [String: String] = [
		"Reduce": "`Update` or `Pullback`",
		"BindingReducer": "`$store.value` and `onChange(of:)`",
		"CombineReducers": "`Features`",
	]

	/// Effect members, written `.name`, and their 2.0 replacements.
	internal static let effectMembers: [String: String] = [
		"run": "`store.addTask { … }`",
		"cancellable": "`@StoreTaskID` and `store.addTask(id:)`",
		"cancel": "`@StoreTaskID` and `store.addTask(id:)`",
		"cached": "nothing: drop it",
	]

	/// Composition calls that take a single key path in 2.0.
	internal static let compositions: Set<String> = ["Scope", "ifLet", "ifCaseLet", "forEach"]

	private func report(_ name: String, _ replacement: String, on node: some SyntaxProtocol) {
		diagnose("Replace 1.x `\(name)` with \(replacement).", on: node)
	}

	public override func visit(_ node: AttributeSyntax) -> SyntaxVisitorContinueKind {
		let name: String = ArchitectureSupport.attributeName(node)
		if let replacement = Self.attributes[name] {
			report("@\(name)", replacement, on: node)
		}
		return .visitChildren
	}

	public override func visit(_ node: IdentifierTypeSyntax) -> SyntaxVisitorContinueKind {
		let name: String = node.name.text
		guard let replacement = Self.types[name] else { return .visitChildren }

		// A bare `Effect` may be a project's own type; 1.x always spells it `Effect<Action>`.
		if name == "Effect", node.genericArgumentClause == nil { return .visitChildren }

		report(name, replacement, on: node)
		return .visitChildren
	}

	public override func visit(_ node: FunctionCallExprSyntax) -> SyntaxVisitorContinueKind {
		if let name = node.calledExpression.as(DeclReferenceExprSyntax.self)?.baseName.text,
			let replacement = Self.calls[name]
		{
			report(name, replacement, on: node.calledExpression)
		}

		if let member = node.calledExpression.as(MemberAccessExprSyntax.self) {
			checkEffectMember(member, arguments: node.arguments, hasTrailingClosure: node.trailingClosure != nil)
		}

		checkComposition(node)
		return .visitChildren
	}

	public override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
		let labels: [String] = node.signature.parameterClause.parameters.map(\.firstName.text)
		if node.name.text == "reduce", labels == ["into", "action"] {
			report("reduce(into:action:)", "a `body` of `Update` and `Pullback` handlers", on: node.name)
		}
		return .visitChildren
	}

	/// `.run { send in … }`, `.cancellable(id:)`, `.cancel(id:)` and `.cached()`. A member with
	/// another shape is someone else's API.
	private func checkEffectMember(
		_ member: MemberAccessExprSyntax,
		arguments: LabeledExprListSyntax,
		hasTrailingClosure: Bool
	) {
		let name: String = member.declName.baseName.text
		guard let replacement = Self.effectMembers[name] else { return }

		let labels: [String] = arguments.map { $0.label?.text ?? "_" }
		let matches: Bool = switch name {
		case "run":
			member.base == nil && (hasTrailingClosure || arguments.last?.expression.is(ClosureExprSyntax.self) == true)

		case "cancellable", "cancel":
			labels.first == "id"

		case "cached":
			arguments.isEmpty && !hasTrailingClosure

		default:
			false
		}
		guard matches else { return }

		report(".\(name)", replacement, on: member.declName)
	}

	/// `Scope(state:action:child:)` and `.ifLet(\.child, action: \.child)`: 2.0 takes one key path.
	private func checkComposition(_ node: FunctionCallExprSyntax) {
		let reference: DeclReferenceExprSyntax? = node.calledExpression.as(DeclReferenceExprSyntax.self)
			?? node.calledExpression.as(MemberAccessExprSyntax.self)?.declName
		guard let reference, Self.compositions.contains(reference.baseName.text) else { return }
		let name: String = reference.baseName.text

		let labels: Set<String> = .init(node.arguments.compactMap { $0.label?.text })
		guard labels.contains("action") else { return }

		diagnose("Replace 1.x `state:` and `action:` arguments with one key path: `\(name)(\\.child)`.", on: reference)
	}
}
