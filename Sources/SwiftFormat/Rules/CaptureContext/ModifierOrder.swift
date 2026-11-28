//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// Attributes, then access, then `override`, then `static`, `class` or `final`.
///
/// Guide: modifier-order (swift-style declarations › Declaration structure).
///
/// ```swift
/// // ❌
/// override internal func viewDidMoveToWindow() {}
/// static public let shared: Cache = .init()
/// public static override var reuseIdentifier: String { "compact" }
///
/// // ✅
/// internal override func viewDidMoveToWindow() {}
/// public static let shared: Cache = .init()
/// public override static var reuseIdentifier: String { "compact" }
/// ```
///
/// The order: the access level and a setter's level (`private(set)`) first, then `override`
/// before `static`, `class` or `final`. Modifiers the guide doesn't order (`mutating`,
/// `nonisolated`, `convenience`, `lazy`, …) keep their places among the others. Attributes aren't
/// modifiers and stay in front.
///
/// Format: Reorders the modifiers; the order has no meaning to the compiler. Modifiers split by a
/// line break or a comment are reported but not moved.
@_spi(Rules)
public final class ModifierOrder: SyntaxFormatRule {
	public override class var ruleName: String { "modifier-order" }

	public static let summary: String = "Order modifiers: access, `override`, then `static`, `class` or `final`."

	public override func visit(_ node: SourceFileSyntax) -> SourceFileSyntax {
		let collector: ModifierOrderCollector = .init(rule: self)
		collector.walk(node)
		return isRewriting ? collector.edits.apply(to: node) : node
	}

	/// Where a modifier goes: lower first; others keep their written order after the ranked ones.
	internal static func rank(of modifier: DeclModifierSyntax) -> Int {
		if modifier.isAccessLevel { return 0 }
		if modifier.isSetterAccessLevel { return 1 }
		switch modifier.name.tokenKind {
		case .keyword(.override): return 2
		case .keyword(.static), .keyword(.class), .keyword(.final): return 3
		default: return 4
		}
	}

	/// The modifiers in order, each keeping the trivia of the position it moves to: the access
	/// levels first, then the rest in place, except that `override`, `static`, `class` and `final`
	/// are sorted among the places they hold. Modifiers the guide doesn't order (`nonisolated`,
	/// `mutating`, …) don't move: `nonisolated private static` becomes `private nonisolated static`.
	internal static func ordered(_ modifiers: DeclModifierListSyntax) -> DeclModifierListSyntax {
		let original: [DeclModifierSyntax] = Array(modifiers)
		let access: [DeclModifierSyntax] = original.filter { rank(of: $0) < 2 }.sorted { rank(of: $0) < rank(of: $1) }
		var rest: [DeclModifierSyntax] = original.filter { rank(of: $0) >= 2 }
		let ordered: [DeclModifierSyntax] = rest.filter { rank(of: $0) < 4 }.enumerated()
			.sorted { (rank(of: $0.element), $0.offset) < (rank(of: $1.element), $1.offset) }
			.map(\.element)
		var next: Int = 0
		for index in rest.indices where rank(of: rest[index]) < 4 {
			rest[index] = ordered[next]
			next += 1
		}
		let sorted: [DeclModifierSyntax] = access + rest

		let placed: [DeclModifierSyntax] = sorted.enumerated().map { index, modifier in
			var result: DeclModifierSyntax = modifier
			result.leadingTrivia = original[index].leadingTrivia
			result.trailingTrivia = original[index].trailingTrivia
			return result
		}

		return DeclModifierListSyntax(placed)
	}
}

private final class ModifierOrderCollector: SyntaxVisitor {
	let rule: ModifierOrder
	let edits: ModifierEdits = .init()

	init(rule: ModifierOrder) {
		self.rule = rule
		super.init(viewMode: .sourceAccurate)
	}

	override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind { check(node) }
	override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind { check(node) }
	override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind { check(node) }
	override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind { check(node) }
	override func visit(_ node: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind { check(node) }
	override func visit(_ node: ExtensionDeclSyntax) -> SyntaxVisitorContinueKind { check(node) }
	override func visit(_ node: TypeAliasDeclSyntax) -> SyntaxVisitorContinueKind { check(node) }
	override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind { check(node) }
	override func visit(_ node: VariableDeclSyntax) -> SyntaxVisitorContinueKind { check(node) }
	override func visit(_ node: InitializerDeclSyntax) -> SyntaxVisitorContinueKind { check(node) }
	override func visit(_ node: SubscriptDeclSyntax) -> SyntaxVisitorContinueKind { check(node) }

	private func check(_ node: some DeclSyntaxProtocol & WithModifiersSyntax) -> SyntaxVisitorContinueKind {
		let isOrdered: Bool = ModifierOrder.ordered(node.modifiers).map(\.name.text) == node.modifiers.map(\.name.text)
			&& ModifierOrder.ordered(node.modifiers).map { $0.detail?.description } == node.modifiers.map { $0.detail?.description }
		guard rule.shouldFormat(node), !isOrdered, let first = node.modifiers.first else { return .visitChildren }

		rule.diagnose("\(ModifierOrder.summary)", on: first)

		let isSplit: Bool = node.modifiers.enumerated().contains { index, modifier in
			(index > 0 && (modifier.leadingTrivia.hasNewline || modifier.leadingTrivia.hasAnyComments))
			|| modifier.trailingTrivia.hasNewline
			|| modifier.trailingTrivia.hasAnyComments
		}
		guard !isSplit else { return .visitChildren }

		edits.set(node) { ModifierOrder.ordered($0) }
		return .visitChildren
	}
}
