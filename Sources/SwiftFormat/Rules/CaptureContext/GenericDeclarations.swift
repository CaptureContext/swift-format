//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
//===----------------------------------------------------------------------===//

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
/// Format: Gives each name its own line one level in, and `>` its own line.
@_spi(Rules)
public final class GenericDeclarations: SyntaxFormatRule {
	public override class var ruleName: String { "generic-declarations" }

	public static let summary: String = "Put each generic parameter on its own line: the list is too long for one line."

	/// The most a one-line list may measure: the number of names plus the longest name's length.
	public static let inlineMeasure: Int = 8

	public override func visit(_ node: SourceFileSyntax) -> SourceFileSyntax {
		let collector: GenericDeclarationsCollector = .init(rule: self, tree: node)
		collector.walk(node)
		return isRewriting ? collector.edits.apply(to: node) : node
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
