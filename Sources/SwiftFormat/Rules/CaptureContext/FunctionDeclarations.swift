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
/// - A generic function or initializer puts even one parameter on its own line, unless the whole
///   declaration is on one line (`func id<T>(_ value: T) -> T { value }`).
/// A signature already written one parameter per line stays so.
///
/// Format: Gives each parameter its own line one level in, and `)` its own line, with the effects
/// and return type after it.
@_spi(Rules)
public final class FunctionDeclarations: SyntaxFormatRule {
	public override class var ruleName: String { "function-declarations" }

	public static let summary: String = "Put each parameter on its own line: two or more parameters, or a signature past its line limit."

	public static let genericSummary: String = "Put a generic function's parameter on its own line, unless the whole function is on one line."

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

		let signatureText: String? = signature.lastToken(viewMode: .sourceAccurate)
			.flatMap { list.leftParen.firstTokenOnLine.singleLineText(through: $0) }
		let measure: LineMeasure = rule.context.lineMeasure
		let indentation: String = list.leftParen.lineIndentation

		// One parameter is measured against the limit scaled for the count; the short-names
		// exception against the plain preferred line length.
		let fits: Bool = signatureText.map { measure.fits(length: $0.count, indentation: indentation, elements: count) } ?? true
		let fitsUnscaled: Bool = signatureText.map { measure.fits(length: $0.count, indentation: indentation) } ?? true

		let isForced: Bool = Self.isGenericWithBlockBody(declaration)
			|| count >= 2 && !(fitsUnscaled && Self.hasShortParameterNames(signature.parameterClause))
		let isTooLong: Bool = count >= 2 ? !fitsUnscaled : !fits

		guard isForced || isTooLong else { return }

		let message: String = count == 1 && !isTooLong ? FunctionDeclarations.genericSummary : FunctionDeclarations.summary
		rule.diagnose("\(message)", on: list.leftParen)

		if !list.holdsUnmovableContent {
			edits.expand(list, unit: rule.context.indentationUnit)
		}
	}

	/// A generic function or initializer puts even one parameter on its own line, unless the whole
	/// declaration, body included, is on one line: `func id<T>(_ value: T) -> T { value }`.
	private static func isGenericWithBlockBody(_ declaration: Syntax) -> Bool {
		let body: CodeBlockSyntax?
		if let function = declaration.as(FunctionDeclSyntax.self), function.genericParameterClause != nil {
			body = function.body
		} else if let initializer = declaration.as(InitializerDeclSyntax.self), initializer.genericParameterClause != nil {
			body = initializer.body
		} else {
			return false
		}

		guard let body else { return false }
		return declaration.trimmedDescription.contains(where: \.isNewline) && body.rightBrace.leadingTrivia.hasNewline
	}

	/// The exception to "two or more parameters go one per line", when the signature fits the
	/// preferred line length: at most three parameters, each with an internal name of one to three
	/// characters; the label counts only when there is no other name (`byID id` counts as `id`). `(_ a: Int, _ b: Int)`, `(lhs: Self, rhs: Self)`.
	private static func hasShortParameterNames(_ clause: FunctionParameterClauseSyntax) -> Bool {
		clause.parameters.count <= 3 && clause.parameters.allSatisfy { parameter in
			(1...3).contains((parameter.secondName ?? parameter.firstName).text.count)
		}
	}
}
