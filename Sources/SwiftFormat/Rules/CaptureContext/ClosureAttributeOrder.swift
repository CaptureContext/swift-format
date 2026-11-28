//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// Order what precedes a closure type from the outside in: specifiers, then `@autoclosure`,
/// `@escaping`, `@convention`, `@Sendable`, and the isolation last, right before the parameters.
///
/// Guide: closure-attribute-order (swift-style declarations › Closure types).
///
/// ```swift
/// // ❌
/// public func schedule(_ job: @escaping @MainActor @Sendable () -> Void) {}
/// public func log(_ message: @escaping @autoclosure () -> String) {}
///
/// // ✅
/// public func schedule(_ job: @escaping @Sendable @MainActor () -> Void) {}
/// public func log(_ message: @autoclosure @escaping () -> String) {}
/// ```
///
/// The isolation is `@isolated(any)` or a global actor (`@MainActor`, any other capitalized
/// attribute). Attributes the guide doesn't order keep their places. Specifiers (`sending`,
/// `inout`) already come first in Swift's grammar.
///
/// Format: Reorders the attributes; their order has no meaning to the compiler. Attributes split by
/// a line break, a comment or `#if` are reported but not moved.
@_spi(Rules)
public final class ClosureAttributeOrder: SyntaxFormatRule {
	public override class var ruleName: String { "closure-attribute-order" }

	public static let summary: String = "Order closure type attributes: `@autoclosure`, `@escaping`, `@convention`, `@Sendable`, then the isolation."

	public override func visit(_ node: SourceFileSyntax) -> SourceFileSyntax {
		let collector: Collector = .init(rule: self)
		collector.walk(node)
		guard isRewriting, !collector.reorders.isEmpty else { return node }
		return Rewriter(reorders: collector.reorders).visit(node)
	}

	/// Where an attribute goes, or nil for one the guide doesn't order.
	private static func rank(of element: AttributeListSyntax.Element) -> Int? {
		guard case .attribute(let attribute) = element else { return nil }
		let name: String = attribute.attributeName.trimmedDescription

		switch name {
		case "autoclosure": return 0
		case "escaping": return 1
		case "convention": return 2
		case "Sendable": return 3
		case "isolated": return 4
		default: return name.first?.isUppercase == true ? 4 : nil
		}
	}

	/// The attributes with the ordered ones sorted among the places they hold, each keeping the
	/// trivia of its new place.
	fileprivate static func ordered(_ attributes: AttributeListSyntax) -> AttributeListSyntax {
		let original: [AttributeListSyntax.Element] = Array(attributes)
		let ranked: [AttributeListSyntax.Element] = original.enumerated()
			.filter { rank(of: $0.element) != nil }
			.sorted { (rank(of: $0.element)!, $0.offset) < (rank(of: $1.element)!, $1.offset) }
			.map(\.element)

		var next: Int = 0
		let placed: [AttributeListSyntax.Element] = original.map { element in
			guard rank(of: element) != nil else { return element }
			var moved: AttributeListSyntax.Element = ranked[next]
			moved.leadingTrivia = element.leadingTrivia
			moved.trailingTrivia = element.trailingTrivia
			next += 1
			return moved
		}

		return AttributeListSyntax(placed)
	}

	private final class Collector: SyntaxVisitor {
		let rule: ClosureAttributeOrder
		var reorders: Set<SyntaxIdentifier> = []

		init(rule: ClosureAttributeOrder) {
			self.rule = rule
			super.init(viewMode: .sourceAccurate)
		}

		override func visit(_ node: AttributedTypeSyntax) -> SyntaxVisitorContinueKind {
			let attributes: AttributeListSyntax = node.attributes
			guard
				rule.shouldFormat(node),
				ClosureAttributeOrder.ordered(attributes).map(\.trimmedDescription) != attributes.map(\.trimmedDescription),
				let first = attributes.first
			else { return .visitChildren }

			rule.diagnose("\(ClosureAttributeOrder.summary)", on: first)

			let isSplit: Bool = attributes.contains { element in
				if case .ifConfigDecl = element { return true }
				return element.trailingTrivia.hasNewline || element.trailingTrivia.hasAnyComments
					|| (element.id != first.id && (element.leadingTrivia.hasNewline || element.leadingTrivia.hasAnyComments))
			}
			if !isSplit { reorders.insert(node.id) }
			return .visitChildren
		}
	}

	private final class Rewriter: SyntaxRewriter {
		let reorders: Set<SyntaxIdentifier>

		init(reorders: Set<SyntaxIdentifier>) {
			self.reorders = reorders
			super.init(viewMode: .sourceAccurate)
		}

		override func visit(_ node: AttributedTypeSyntax) -> TypeSyntax {
			let id: SyntaxIdentifier = node.id
			let visited: TypeSyntax = super.visit(node)
			guard var result = visited.as(AttributedTypeSyntax.self) else { return visited }
			if reorders.contains(id) { result.attributes = ClosureAttributeOrder.ordered(result.attributes) }
			return TypeSyntax(result)
		}
	}
}
