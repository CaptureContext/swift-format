//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// What the argument and parameter layout rules share: how long a shape is against the preferred
// line limit, the shape of a parenthesized list, and how to give each element its own line.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

// MARK: - Line limit

/// The preferred line limit, scaled down for lists with more elements.
internal struct LineMeasure {
	let limit: PreferredLineLimit
	let tabWidth: Int

	/// The share of the limit a list of `elements` may take: all of it for one element, half of it
	/// for ten or more, in a straight line between.
	internal static func scale(forElements elements: Int) -> Double {
		guard elements > 1 else { return 1 }
		return max(0.5, 1 - 0.5 * Double(elements - 1) / 9)
	}

	/// Whether a construct `localLength` characters long fits the local limit, and the line it is
	/// on, `lineLength` characters after `indentation`, fits the global one.
	internal func fits(
		localLength: Int,
		lineLength: Int,
		indentation: String,
		elements: Int
	) -> Bool {
		let scale: Double = Self.scale(forElements: elements)
		guard Double(localLength) <= Double(limit.local) * scale else { return false }

		if let global = limit.global {
			let width: Int = indentation.reduce(0) { $0 + ($1 == "\t" ? tabWidth : 1) }
			return Double(width + lineLength) <= Double(global) * scale
		}

		return true
	}

	/// Whether text `length` characters long, on a line indented by `indentation`, fits.
	internal func fits(
		length: Int,
		indentation: String,
		elements: Int = 1
	) -> Bool {
		let scale: Double = Self.scale(forElements: elements)
		guard Double(length) <= Double(limit.local) * scale else { return false }

		if let global = limit.global {
			let width: Int = indentation.reduce(0) { $0 + ($1 == "\t" ? tabWidth : 1) }
			return Double(width + length) <= Double(global) * scale
		}

		return true
	}
}

extension Context {
	internal var lineMeasure: LineMeasure {
		.init(limit: configuration.preferredLineLimit, tabWidth: configuration.tabWidth)
	}
}

// MARK: - Text on one line

extension SyntaxProtocol {
	/// Where a measurement of this node's line starts: the line's first token, or, inside a
	/// closure that opens on the same line, the closure's first token after `{`, since the closure
	/// is measured as its own line.
	internal var measurementStart: TokenSyntax? {
		guard let first = firstToken(viewMode: .sourceAccurate) else { return nil }
		let lineStart: TokenSyntax = first.firstTokenOnLine

		var ancestor: Syntax? = parent
		while let node = ancestor {
			if
				let closure = node.as(ClosureExprSyntax.self),
				closure.leftBrace.position >= lineStart.position,
				let inside = closure.leftBrace.nextToken(viewMode: .sourceAccurate),
				inside.singleLineText(through: first) != nil
			{
				return inside
			}
			ancestor = node.parent
		}

		return lineStart
	}
}

extension TokenSyntax {
	/// The source from this token through `last`, without this token's leading trivia or `last`'s
	/// trailing trivia, when it is all on one line.
	internal func singleLineText(through last: TokenSyntax) -> String? {
		var text: String = ""
		var token: TokenSyntax = self

		while true {
			if token.id != id {
				guard !token.leadingTrivia.hasNewline else { return nil }
				text += token.leadingTrivia.description
			}

			text += token.text

			if token.id == last.id { return text }
			guard !token.trailingTrivia.hasNewline else { return nil }
			text += token.trailingTrivia.description

			guard let next = token.nextToken(viewMode: .sourceAccurate) else { return nil }
			token = next
		}
	}
}

// MARK: - Lists

/// A parenthesized list of call arguments or function parameters.
internal struct ListShape {
	internal let leftParen: TokenSyntax
	internal let rightParen: TokenSyntax
	internal let elements: [Syntax]

	/// The elements that count toward the layout: for a call, all but the closures written last,
	/// which read like trailing closures.
	internal let counted: [Syntax]

	/// How many of the counted elements have a label.
	internal let labeled: Int

	internal init?(call: FunctionCallExprSyntax) {
		guard let leftParen = call.leftParen, let rightParen = call.rightParen else { return nil }

		let arguments: [LabeledExprSyntax] = Array(call.arguments)
		// Closures at the end read like trailing closures, and trailing-closures moves them there.
		let closureCount: Int = arguments.reversed().prefix { $0.expression.is(ClosureExprSyntax.self) }.count
		let counted: [LabeledExprSyntax] = Array(arguments.dropLast(closureCount))

		self.leftParen = leftParen
		self.rightParen = rightParen
		self.elements = arguments.map(Syntax.init)
		self.counted = counted.map(Syntax.init)
		self.labeled = counted.count { $0.label != nil }
	}

	internal init?(macro: MacroExpansionExprSyntax) {
		guard let leftParen = macro.leftParen, let rightParen = macro.rightParen else { return nil }

		let arguments: [LabeledExprSyntax] = Array(macro.arguments)
		// Closures at the end read like trailing closures, and trailing-closures moves them there.
		let closureCount: Int = arguments.reversed().prefix { $0.expression.is(ClosureExprSyntax.self) }.count
		let counted: [LabeledExprSyntax] = Array(arguments.dropLast(closureCount))

		self.leftParen = leftParen
		self.rightParen = rightParen
		self.elements = arguments.map(Syntax.init)
		self.counted = counted.map(Syntax.init)
		self.labeled = counted.count { $0.label != nil }
	}

	internal init(clause: FunctionParameterClauseSyntax) {
		let parameters: [FunctionParameterSyntax] = Array(clause.parameters)

		self.leftParen = clause.leftParen
		self.rightParen = clause.rightParen
		self.elements = parameters.map(Syntax.init)
		self.counted = self.elements
		self.labeled = parameters.count { $0.firstName.tokenKind != .wildcard }
	}

	/// A parenthesized type list: a function type's parameters or a tuple type's elements.
	internal init(
		leftParen: TokenSyntax,
		elements: [Syntax],
		rightParen: TokenSyntax
	) {
		self.leftParen = leftParen
		self.rightParen = rightParen
		self.elements = elements
		self.counted = elements
		self.labeled = 0
	}

	/// A generic parameter list, `<` and `>` taking the places of the parentheses.
	internal init(genericClause clause: GenericParameterClauseSyntax) {
		self.leftParen = clause.leftAngle
		self.rightParen = clause.rightAngle
		self.elements = clause.parameters.map(Syntax.init)
		self.counted = self.elements
		self.labeled = 0
	}

	private static func startsLine(_ node: Syntax) -> Bool {
		node.firstToken(viewMode: .sourceAccurate)?.leadingTrivia.hasNewline ?? false
	}

	/// Every element starts on the line of `(`, and `)` closes on the last element's line.
	internal var isInline: Bool {
		!elements.contains(where: Self.startsLine) && !rightParen.leadingTrivia.hasNewline
	}

	/// The first element is on the line of `(` and a later one starts a line.
	internal var isObjectiveCStyle: Bool {
		guard let first = elements.first, elements.count > 1 else { return false }
		return !Self.startsLine(first) && elements.dropFirst().contains(where: Self.startsLine)
	}

	/// Every element and `)` start their own lines.
	internal var isExpanded: Bool {
		!elements.isEmpty && elements.allSatisfy(Self.startsLine) && rightParen.leadingTrivia.hasNewline
	}

	/// The elements hold a comment or a multiline string literal, whose lines this layout doesn't
	/// move.
	internal var holdsUnmovableContent: Bool {
		guard let first = elements.first?.firstToken(viewMode: .sourceAccurate) else { return false }

		var token: TokenSyntax = first
		while token.id != rightParen.id {
			if token.tokenKind == .multilineStringQuote || token.leadingTrivia.hasAnyComments || token.trailingTrivia.hasAnyComments {
				return true
			}
			guard let next = token.nextToken(viewMode: .sourceAccurate) else { break }
			token = next
		}

		return leftParen.trailingTrivia.hasAnyComments || rightParen.leadingTrivia.hasAnyComments
	}
}

// MARK: - Edits

extension LayoutEdits {
	/// The indentation of the line a token is on, counting line breaks these edits add or remove.
	internal func effectiveLineIndentation(of token: TokenSyntax) -> String {
		var current: TokenSyntax = token

		while !leadingTrivia(of: current).hasNewline, let previous = current.previousToken(viewMode: .sourceAccurate) {
			if trailingTrivia(of: previous).hasNewline { break }
			current = previous
		}

		return leadingTrivia(of: current).indentationAfterLastNewline ?? current.lineIndentation
	}

	/// The text of the line `token` is on, as these edits leave it, from its first token through
	/// `end`, and the line's indentation; nil when that isn't one line.
	internal func lineText(
		of token: TokenSyntax,
		through end: TokenSyntax
	) -> (text: String, indentation: String)? {
		var start: TokenSyntax = token
		while !leadingTrivia(of: start).hasNewline, let previous = start.previousToken(viewMode: .sourceAccurate) {
			if trailingTrivia(of: previous).hasNewline { break }
			start = previous
		}

		var text: String = ""
		var current: TokenSyntax = start
		while true {
			if current.id != start.id {
				guard !leadingTrivia(of: current).hasNewline else { return nil }
				text += leadingTrivia(of: current).description
			}
			text += current.text
			if current.id == end.id { break }
			guard !trailingTrivia(of: current).hasNewline else { return nil }
			text += trailingTrivia(of: current).description
			guard let next = current.nextToken(viewMode: .sourceAccurate) else { return nil }
			current = next
		}

		return (text, effectiveLineIndentation(of: start))
	}

	/// Gives each element its own line one level in from the line of `(`, and `)` its own line at
	/// that line's indentation. The elements' own continuation lines move with them.
	internal func expand(
		_ list: ListShape,
		unit: String
	) {
		let lineIndentation: String = effectiveLineIndentation(of: list.leftParen)
		let inner: String = lineIndentation + unit

		setTrailingTrivia(trailingTrivia(of: list.leftParen).withoutTrailingWhitespace, of: list.leftParen)

		for element in list.elements {
			guard let first = element.firstToken(viewMode: .sourceAccurate) else { continue }

			// The comma before the element, or `(`, ends its line.
			if let previous = first.previousToken(viewMode: .sourceAccurate) {
				setTrailingTrivia(trailingTrivia(of: previous).withoutTrailingWhitespace, of: previous)
			}

			if let indentation = leadingTrivia(of: first).indentationAfterLastNewline {
				setIndentation(inner, of: first)
				shiftContinuationLines(of: element, from: indentation, to: inner)
			} else {
				setLeadingTrivia(newLine(indentation: inner), of: first)
				shiftContinuationLines(of: element, from: lineIndentation, to: inner)
			}
		}

		if let previous = list.rightParen.previousToken(viewMode: .sourceAccurate) {
			setTrailingTrivia(trailingTrivia(of: previous).withoutTrailingWhitespace, of: previous)
		}
		setLeadingTrivia(newLine(indentation: lineIndentation), of: list.rightParen)
	}
}
