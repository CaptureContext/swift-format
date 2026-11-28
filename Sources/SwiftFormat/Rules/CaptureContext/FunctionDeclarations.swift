//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// One parameter stays on the line of `(` when the signature fits; two or more go one per line.
///
/// Guide: function-declarations (swift-style declarations › Functions).
///
/// ```swift
/// internal func select(_ tab: Tab) {} // ✅
/// internal func sum(_ a: Int, _ b: Int) -> Int { a + b } // ✅ names of one to three characters
///
/// // ✅
/// internal init(
/// 	title: String,
/// 	count: Int
/// ) {
/// ```
///
/// For a function or initializer whose parameters are all on the line of `(`:
/// - Two or more parameters go one per line, even when the signature fits.
/// - One parameter stays when the signature, from the start of its line through the return type,
///   fits the preferred line limit.
/// - Except at most three parameters whose internal names have one to three characters, when the
///   signature fits: `(_ a: Int, _ b: Int)` and `(lhs: Self, rhs: Self)` stay, `(title: String,
///   count: Int)` doesn't. See `hasShortParameterNames`.
/// A signature already written one parameter per line stays so.
///
/// Format: Gives each parameter its own line one level in, and `)` its own line, with the effects
/// and return type after it.
@_spi(Rules)
public final class FunctionDeclarations: SyntaxFormatRule {
	public override class var ruleName: String { "function-declarations" }

	public static let summary: String = "Put each parameter on its own line: two or more parameters, or a signature past its line limit."

	public override func visit(_ node: SourceFileSyntax) -> SourceFileSyntax {
		let collector: FunctionDeclarationsCollector = .init(rule: self, tree: node)
		collector.walk(node)
		return isRewriting ? collector.edits.apply(to: node) : node
	}
}

private final class FunctionDeclarationsCollector: SyntaxVisitor {
	let rule: FunctionDeclarations
	let edits: LayoutEdits

	init(rule: FunctionDeclarations, tree: SourceFileSyntax) {
		self.rule = rule
		self.edits = .init(for: tree)
		super.init(viewMode: .sourceAccurate)
	}

	override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
		check(node.signature, in: Syntax(node))
		return .visitChildren
	}

	override func visit(_ node: InitializerDeclSyntax) -> SyntaxVisitorContinueKind {
		check(node.signature, in: Syntax(node))
		return .visitChildren
	}

	private func check(
		_ signature: FunctionSignatureSyntax,
		in declaration: Syntax
	) {
		let list: ListShape = .init(clause: signature.parameterClause)
		let count: Int = list.counted.count

		guard rule.shouldFormat(declaration), count > 0, list.isInline else { return }

		let fits: Bool = {
			guard
				let end = signature.lastToken(viewMode: .sourceAccurate),
				let text = list.leftParen.firstTokenOnLine.singleLineText(through: end)
			else { return true }

			return rule.context.lineMeasure.fits(length: text.count, indentation: list.leftParen.lineIndentation, elements: count)
		}()

		let isForced: Bool = count >= 2 && !(fits && Self.hasShortParameterNames(signature.parameterClause))

		guard isForced || !fits else { return }

		rule.diagnose("\(FunctionDeclarations.summary)", on: list.leftParen)

		if !list.holdsUnmovableContent {
			edits.expand(list, unit: rule.context.indentationUnit)
		}
	}

	/// The exception to "two or more parameters go one per line", when the signature fits: at most
	/// three parameters, each with an internal name (the label when there is no other) of one to
	/// three characters. `(_ a: Int, _ b: Int)`, `(lhs: Self, rhs: Self)`.
	private static func hasShortParameterNames(_ clause: FunctionParameterClauseSyntax) -> Bool {
		clause.parameters.count <= 3 && clause.parameters.allSatisfy { parameter in
			(1...3).contains((parameter.secondName ?? parameter.firstName).text.count)
		}
	}
}
