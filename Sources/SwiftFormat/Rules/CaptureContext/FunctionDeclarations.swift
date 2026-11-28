//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// A function's parameters go on one line when the signature is short and light, and one per
/// line otherwise.
///
/// Guide: function-declarations (swift-style declarations › Functions).
///
/// ```swift
/// internal func select(_ tab: Tab) {} // ✅
/// internal func sum(_ a: Int, _ b: Int) -> Int { a + b } // ✅
///
/// // ✅
/// internal func sendRequest(
/// 	_ request: URLRequest,
/// 	using session: URLSession
/// ) async throws -> (Data, Response) {
/// ```
///
/// Measured, for a function or initializer whose parameters are all on the line of `(`:
/// - Three or more parameters, or two that both have labels, go one per line.
/// - Otherwise the signature, from the start of its line through the return type, must fit the
///   preferred line limit scaled for the parameter count.
/// A signature already written one parameter per line stays so.
///
/// Format: Gives each parameter its own line one level in, and `)` its own line, with the effects
/// and return type after it.
@_spi(Rules)
public final class FunctionDeclarations: SyntaxFormatRule {
	public override class var ruleName: String { "function-declarations" }

	public static let summary: String = "Put each parameter on its own line: three or more parameters, two labeled ones, or a signature past its line limit."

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

		let isForced: Bool = count >= 3 || (count == 2 && list.labeled == 2)
		let fits: Bool = {
			guard
				let end = signature.lastToken(viewMode: .sourceAccurate),
				let text = list.leftParen.firstTokenOnLine.singleLineText(through: end)
			else { return true }

			return rule.context.lineMeasure.fits(length: text.count, indentation: list.leftParen.lineIndentation, elements: count)
		}()

		guard isForced || !fits else { return }

		rule.diagnose("\(FunctionDeclarations.summary)", on: list.leftParen)

		if !list.holdsUnmovableContent {
			edits.expand(list, unit: rule.context.indentationUnit)
		}
	}
}
