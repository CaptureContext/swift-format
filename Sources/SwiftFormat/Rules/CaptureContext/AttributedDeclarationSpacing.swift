//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format. Ported from the arx-browser StyleChecker.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// Separate an attributed declaration from adjacent declarations with a blank line.
///
/// Guide: attributed-declaration-spacing (swift-style declarations › General rules).
///
/// ```swift
/// // ❌
/// @Dependency(\.someDependency1)
/// var someDependency1
/// @Dependency(\.someDependency2)
/// var someDependency2
///
/// // ✅
/// @Dependency(\.someDependency1)
/// var someDependency1
///
/// @Dependency(\.someDependency2)
/// var someDependency2
/// ```
///
/// `@testable import` is an import, grouped with the others, not an attributed declaration. The
/// blank line goes above a declaration's comments, which belong to it. In a code block, only
/// declaration neighbours count: the StyleChecker also reported a statement right after an
/// attributed local, which its own message ("A declaration after…") and the guide ("adjacent
/// declarations") don't ask for.
///
/// Format: Opens a blank line above the declaration and its comments. A declaration that shares a
/// line with the previous one is reported but not moved.
@_spi(Rules)
public final class AttributedDeclarationSpacing: SyntaxFormatRule {
	public override class var ruleName: String { "attributed-declaration-spacing" }

	public static let summary: String = "Separate an attributed declaration from adjacent declarations with a blank line."

	public override func visit(_ node: SourceFileSyntax) -> SourceFileSyntax {
		let collector: AttributedDeclarationSpacingCollector = .init(rule: self, lines: .init(node), tree: node)
		collector.walk(node)
		return isRewriting ? collector.edits.apply(to: node) : node
	}
}

private final class AttributedDeclarationSpacingCollector: SyntaxVisitor {
	let rule: AttributedDeclarationSpacing
	let file: SourceLines
	let edits: LayoutEdits

	init(
		rule: AttributedDeclarationSpacing,
		lines: SourceLines,
		tree: SourceFileSyntax
	) {
		self.rule = rule
		self.edits = .init(for: tree)
		self.file = lines
		super.init(viewMode: .sourceAccurate)
	}

	override func visit(_ node: MemberBlockItemListSyntax) -> SyntaxVisitorContinueKind {
		check(node.map { Syntax($0) }, declarations: node.map { Syntax($0.decl) })
		return .visitChildren
	}

	override func visit(_ node: CodeBlockItemListSyntax) -> SyntaxVisitorContinueKind {
		check(node.map { Syntax($0) }, declarations: node.map { Syntax($0.item) })
		return .visitChildren
	}

	/// - Parameters:
	///   - items: The list's items, whose leading trivia holds the line breaks between them.
	///   - declarations: What each item holds.
	private func check(
		_ items: [Syntax],
		declarations: [Syntax]
	) {
		var separated: Set<SyntaxIdentifier> = []

		func separate(
			_ index: Int,
			message: Finding.Message
		) {
			let item: Syntax = items[index]
			guard rule.shouldFormat(item), !separated.contains(item.id) else { return }

			separated.insert(item.id)
			rule.diagnose(message, on: declarations[index])

			guard
				let first = item.firstToken(viewMode: .sourceAccurate),
				let trivia = edits.leadingTrivia(of: first).addingBlankLine()
			else { return }

			edits.setLeadingTrivia(trivia, of: first)
		}

		for (index, declaration) in declarations.enumerated() where Self.hasAttributes(declaration) {
			let firstLine: Int = file.firstLineIncludingComments(of: items[index])

			if index > 0, declarations[index - 1].is(DeclSyntax.self), !file.isBlank(line: firstLine - 1) {
				separate(index, message: "An attributed declaration needs a blank line before it.")
			}

			// A following attributed declaration reports its own missing line. In a code block, the
			// neighbours that count are declarations, as the guide and the message say; a statement
			// after an attributed local keeps the author's grouping.
			let nextIndex: Int = index + 1
			guard
				declarations.indices.contains(nextIndex),
				declarations[nextIndex].is(DeclSyntax.self),
				!Self.hasAttributes(declarations[nextIndex])
			else { continue }

			if !file.isBlank(line: file.firstLineIncludingComments(of: items[nextIndex]) - 1) {
				separate(nextIndex, message: "A declaration after an attributed one needs a blank line before it.")
			}
		}
	}

	private static func hasAttributes(_ node: Syntax) -> Bool {
		guard
			!node.is(ImportDeclSyntax.self),
			let declaration = node.asProtocol(WithAttributesSyntax.self)
		else { return false }

		return !declaration.attributes.isEmpty
	}
}
