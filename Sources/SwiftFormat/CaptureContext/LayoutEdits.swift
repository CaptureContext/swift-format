//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// The fork does not route output through `PrettyPrinter`. Layout rules instead edit the trivia of
// the tokens they own and leave every other byte as written. A rule collects its edits while it
// reads the original, attached tree (so it can look at neighbouring tokens and lines), then applies
// them in one pass.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// Replacement trivia for tokens of one tree, keyed by token identity.
internal final class LayoutEdits {
	private var leading: [SyntaxIdentifier: Trivia] = [:]
	private var trailing: [SyntaxIdentifier: Trivia] = [:]
	private var removed: Set<SyntaxIdentifier> = []

	/// The line break inserted lines use: the kind the file already uses.
	internal let lineBreak: TriviaPiece

	/// - Parameter tree: The tree the edits are for, whose first line break decides the kind
	///   inserted line breaks are.
	internal init(for tree: some SyntaxProtocol) {
		self.lineBreak = Self.lineBreak(in: tree)
	}

	/// A line break followed by `indentation`.
	internal func newLine(indentation: String) -> Trivia {
		Trivia(pieces: [lineBreak] + Trivia(indentation: indentation).pieces)
	}

	/// One line break of the kind the tree's first line break is, `\n` if it has none.
	internal static func lineBreak(in tree: some SyntaxProtocol) -> TriviaPiece {
		for token in tree.tokens(viewMode: .sourceAccurate) {
			for piece in token.leadingTrivia.pieces + token.trailingTrivia.pieces {
				switch piece {
				case .carriageReturnLineFeeds: return .carriageReturnLineFeeds(1)
				case .carriageReturns: return .carriageReturns(1)
				case .newlines: return .newlines(1)
				default: continue
				}
			}
		}

		return .newlines(1)
	}

	internal var isEmpty: Bool { leading.isEmpty && trailing.isEmpty && removed.isEmpty }

	/// The leading trivia the token will have, counting edits made so far.
	internal func leadingTrivia(of token: TokenSyntax) -> Trivia {
		leading[token.id] ?? token.leadingTrivia
	}

	/// The trailing trivia the token will have, counting edits made so far.
	internal func trailingTrivia(of token: TokenSyntax) -> Trivia {
		trailing[token.id] ?? token.trailingTrivia
	}

	internal func setLeadingTrivia(_ trivia: Trivia, of token: TokenSyntax) {
		leading[token.id] = trivia
	}

	internal func setTrailingTrivia(_ trivia: Trivia, of token: TokenSyntax) {
		trailing[token.id] = trivia
	}

	/// Removes a statement's semicolon, the one token these edits can remove. Its trivia goes with it.
	internal func removeToken(_ semicolon: TokenSyntax) {
		removed.insert(semicolon.id)
	}

	/// Replaces the whitespace after the last newline of the token's leading trivia, which is the
	/// indentation of the line the token starts.
	internal func setIndentation(
		_ indentation: String,
		of token: TokenSyntax
	) {
		setLeadingTrivia(leadingTrivia(of: token).withIndentation(indentation), of: token)
	}

	/// The tree with every edit applied. Returns the tree unchanged when there are no edits.
	internal func apply<Node: SyntaxProtocol>(to node: Node) -> Node {
		guard !isEmpty else { return node }
		return Applier(edits: self).rewrite(node).cast(Node.self)
	}

	private final class Applier: SyntaxRewriter {
		private let edits: LayoutEdits

		init(edits: LayoutEdits) {
			self.edits = edits
			super.init(viewMode: .sourceAccurate)
		}

		override func visit(_ node: CodeBlockItemSyntax) -> CodeBlockItemSyntax {
			let dropsSemicolon: Bool = node.semicolon.map { edits.removed.contains($0.id) } ?? false
			var result: CodeBlockItemSyntax = super.visit(node)
			if dropsSemicolon { result.semicolon = nil }
			return result
		}

		override func visit(_ token: TokenSyntax) -> TokenSyntax {
			let leading: Trivia? = edits.leading[token.id]
			let trailing: Trivia? = edits.trailing[token.id]
			guard leading != nil || trailing != nil else { return token }

			var result: TokenSyntax = token
			if let leading { result.leadingTrivia = leading }
			if let trailing { result.trailingTrivia = trailing }
			return result
		}
	}
}

// MARK: - Trivia

extension Trivia {
	/// Whether the trivia holds a line break.
	internal var hasNewline: Bool {
		contains { piece in
			switch piece {
			case .newlines, .carriageReturns, .carriageReturnLineFeeds: true
			default: false
			}
		}
	}

	/// The spaces and tabs after the last line break, or nil when the trivia has no line break.
	internal var indentationAfterLastNewline: String? {
		guard let newline = pieces.lastIndex(where: \.isLineBreak) else { return nil }
		return Self.whitespace(in: pieces[(newline + 1)...])
	}

	/// The trivia with the whitespace after its last line break replaced. Trivia without a line
	/// break is returned unchanged.
	internal func withIndentation(_ indentation: String) -> Trivia {
		guard let newline = pieces.lastIndex(where: \.isLineBreak) else { return self }

		var result: [TriviaPiece] = Array(pieces[...newline])
		result.append(contentsOf: Trivia(indentation: indentation).pieces)
		result.append(contentsOf: pieces[(newline + 1)...].drop(while: \.isSpaceOrTab))
		return Trivia(pieces: result)
	}

	/// Spaces and tabs that spell `indentation`.
	internal init(indentation: String) {
		var pieces: [TriviaPiece] = []

		for character in indentation {
			switch (character, pieces.last) {
			case ("\t", .tabs(let count)?): pieces[pieces.count - 1] = .tabs(count + 1)
			case ("\t", _): pieces.append(.tabs(1))
			case (_, .spaces(let count)?): pieces[pieces.count - 1] = .spaces(count + 1)
			default: pieces.append(.spaces(1))
			}
		}

		self.init(pieces: pieces)
	}

	/// The trivia with spaces and tabs removed from its end.
	internal var withoutTrailingWhitespace: Trivia {
		Trivia(pieces: Array(pieces.reversed().drop(while: \.isSpaceOrTab).reversed()))
	}

	/// The trivia with one more line break before its first comment or, if it has none, at its
	/// first line break. Used to open a blank line above a declaration and its comments.
	internal func addingBlankLine() -> Trivia? {
		var pieces: [TriviaPiece] = self.pieces

		guard let index = pieces.firstIndex(where: \.isLineBreak) else { return nil }

		switch pieces[index] {
		case .newlines(let count): pieces[index] = .newlines(count + 1)
		case .carriageReturnLineFeeds(let count): pieces[index] = .carriageReturnLineFeeds(count + 1)
		case .carriageReturns(let count): pieces[index] = .carriageReturns(count + 1)
		default: return nil
		}

		return Trivia(pieces: pieces)
	}

	private static func whitespace(in pieces: ArraySlice<TriviaPiece>) -> String {
		var result: String = ""

		for piece in pieces {
			switch piece {
			case .spaces(let count): result += String(repeating: " ", count: count)
			case .tabs(let count): result += String(repeating: "\t", count: count)
			default: return result
			}
		}

		return result
	}
}

extension TriviaPiece {
	/// Whether the piece is a line break of any kind: `\n`, `\r` or `\r\n`.
	///
	/// Not `isNewline`: upstream's `NoCasesWithOnlyFallthrough.swift` declares a module-wide
	/// `isNewline` that shadows swift-syntax's and only counts `\n`.
	internal var isLineBreak: Bool {
		switch self {
		case .newlines, .carriageReturns, .carriageReturnLineFeeds: true
		default: false
		}
	}

	internal var isSpaceOrTab: Bool {
		switch self {
		case .spaces, .tabs: true
		default: false
		}
	}
}

// MARK: - Lines of tokens

extension TokenSyntax {
	/// Whether a line break separates the token from the previous one.
	///
	/// swift-syntax puts line breaks in the leading trivia of the token after them, so this reads
	/// only the token's own trivia. The first token of a file starts a line too.
	internal var startsLine: Bool {
		leadingTrivia.hasNewline || previousToken(viewMode: .sourceAccurate) == nil
	}

	/// The first token on the line this token starts on.
	internal var firstTokenOnLine: TokenSyntax {
		var token: TokenSyntax = self

		while !token.leadingTrivia.hasNewline, let previous = token.previousToken(viewMode: .sourceAccurate) {
			// A block comment can hold a line break in trailing trivia; treat it as the line's end.
			if previous.trailingTrivia.hasNewline { break }
			token = previous
		}

		return token
	}

	/// The indentation of the line this token starts on.
	internal var lineIndentation: String {
		let first: TokenSyntax = firstTokenOnLine

		if let indentation = first.leadingTrivia.indentationAfterLastNewline { return indentation }

		// The first line of the file: whatever whitespace precedes its first token.
		var result: String = ""
		for piece in first.leadingTrivia {
			switch piece {
			case .spaces(let count): result += String(repeating: " ", count: count)
			case .tabs(let count): result += String(repeating: "\t", count: count)
			default: result = ""
			}
		}
		return result
	}

	/// The indentation of the line this token starts on, counting `edits` made so far.
	internal func lineIndentation(counting edits: LayoutEdits) -> String {
		let first: TokenSyntax = firstTokenOnLine
		return edits.leadingTrivia(of: first).indentationAfterLastNewline ?? first.lineIndentation
	}
}

// MARK: - Indentation unit

extension Context {
	/// One level of indentation as configured, such as a tab.
	internal var indentationUnit: String {
		switch configuration.indentation {
		case .tabs(let count): String(repeating: "\t", count: count)
		case .spaces(let count): String(repeating: " ", count: count)
		}
	}
}

// MARK: - Shifting lines

extension LayoutEdits {
	/// Moves every line that one of `tokens` starts from `oldIndentation` to `newIndentation`,
	/// keeping whatever indentation they had beyond it.
	///
	/// Lines that don't start with `oldIndentation` are left alone. Returns false, and changes
	/// nothing, when the tokens include a multiline string literal, whose lines carry their
	/// indentation in the literal's text rather than in trivia.
	@discardableResult
	internal func shiftLines(
		of tokens: [TokenSyntax],
		from oldIndentation: String,
		to newIndentation: String
	) -> Bool {
		let holdsMultilineString: Bool = tokens.contains { $0.tokenKind == .multilineStringQuote }
		guard !holdsMultilineString else { return false }
		guard oldIndentation != newIndentation else { return true }

		for token in tokens {
			let trivia: Trivia = leadingTrivia(of: token)
			guard
				let indentation = trivia.indentationAfterLastNewline,
				indentation.hasPrefix(oldIndentation)
			else { continue }

			setIndentation(newIndentation + indentation.dropFirst(oldIndentation.count), of: token)
		}

		return true
	}

	/// Moves the lines that start inside `node`, after its first token. See
	/// ``shiftLines(of:from:to:)``.
	@discardableResult
	internal func shiftContinuationLines(
		of node: some SyntaxProtocol,
		from oldIndentation: String,
		to newIndentation: String
	) -> Bool {
		shiftLines(
			of: Array(node.tokens(viewMode: .sourceAccurate).dropFirst()),
			from: oldIndentation,
			to: newIndentation
		)
	}
}
