//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format. Ported from the arx-browser StyleChecker.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// Put every attribute on its own line.
///
/// Guide: attribute-own-line (swift-style declarations › General rules).
///
/// ```swift
/// @MainActor @objc internal func refresh() {} // ❌
///
/// // ✅
/// @MainActor
/// @objc
/// internal func refresh() {}
/// ```
///
/// Declaration attributes only: parameter, type and closure attributes such as `@escaping` and
/// `@MainActor in` sit inline. Imports keep `@testable` and `@_exported` on their line.
///
/// Format: Breaks the line after each attribute that shares it with what follows, at the
/// attribute's indentation. An attribute list that doesn't start its own line (`{ @State var`)
/// or is followed by a comment is reported but not moved.
@_spi(Rules)
public final class AttributeOwnLine: SyntaxFormatRule {
	public override class var ruleName: String { "attribute-own-line" }

	public static let summary: String = "Put every attribute on its own line."

	public override func visit(_ node: SourceFileSyntax) -> SourceFileSyntax {
		let collector: AttributeOwnLineCollector = .init(rule: self, tree: node)
		collector.walk(node)
		return isRewriting ? collector.edits.apply(to: node) : node
	}
}

private final class AttributeOwnLineCollector: SyntaxVisitor {
	let rule: AttributeOwnLine
	let edits: LayoutEdits

	init(rule: AttributeOwnLine, tree: SourceFileSyntax) {
		self.rule = rule
		self.edits = .init(for: tree)
		super.init(viewMode: .sourceAccurate)
	}

	override func visit(_ node: AttributeListSyntax) -> SyntaxVisitorContinueKind {
		guard
			let declaration = node.parent?.as(DeclSyntax.self),
			!declaration.is(ImportDeclSyntax.self),
			let listStart = node.firstToken(viewMode: .sourceAccurate)
		else { return .visitChildren }

		let listStartsLine: Bool = listStart.startsLine

		for attribute in node {
			guard
				rule.shouldFormat(attribute),
				let lastToken = attribute.lastToken(viewMode: .sourceAccurate),
				let nextToken = lastToken.nextToken(viewMode: .sourceAccurate),
				!nextToken.leadingTrivia.hasNewline
			else { continue }

			rule.diagnose("\(AttributeOwnLine.summary)", on: attribute)

			guard
				listStartsLine,
				!lastToken.trailingTrivia.hasAnyComments,
				!nextToken.leadingTrivia.hasAnyComments
			else { continue }

			let indentation: String = listStart.lineIndentation
			edits.setTrailingTrivia(lastToken.trailingTrivia.withoutTrailingWhitespace, of: lastToken)
			edits.setLeadingTrivia(edits.newLine(indentation: indentation), of: nextToken)
		}

		return .visitChildren
	}
}
