//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// Line-level view of a source file, shared by the CaptureContext rules ported from the
// arx-browser StyleChecker. Rules that reason about lines (blank lines between siblings, the
// indentation of the line a token starts on) read them here instead of re-deriving them.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// One file's lines and the positions that map into them.
///
/// Build it from the tree a rule is looking at, not from `Context`, so a format rule that runs
/// after another one sees the lines of the tree it was given.
internal final class SourceLines {
	internal let lines: [Substring]

	/// Lines that hold data or prose rather than code: the inside of multiline string literals
	/// and of block comments. Line rules leave them alone.
	internal private(set) var protectedLines: Set<Int> = []

	internal let converter: SourceLocationConverter

	internal init(_ tree: SourceFileSyntax) {
		self.converter = .init(fileName: "", tree: tree)

		// `\r\n` is one Character, so splitting on newline Characters ends lines where
		// `SourceLocationConverter` does, for LF, CRLF and CR files alike.
		let source: String = tree.description
		self.lines = source.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)

		let protector: Protector = .init(lines: self)
		protector.walk(tree)
	}

	// MARK: Positions

	internal func line(of position: AbsolutePosition) -> Int {
		converter.location(for: position).line
	}

	internal func startLine(of node: some SyntaxProtocol) -> Int {
		line(of: node.positionAfterSkippingLeadingTrivia)
	}

	internal func endLine(of node: some SyntaxProtocol) -> Int {
		line(of: node.endPositionBeforeTrailingTrivia)
	}

	/// The first line of a node counting the comments right above it, so a blank line
	/// before a documented declaration is looked for above its documentation.
	internal func firstLineIncludingComments(of node: some SyntaxProtocol) -> Int {
		var offset: Int = node.position.utf8Offset

		for piece in node.leadingTrivia {
			if piece.isComment { return line(of: AbsolutePosition(utf8Offset: offset)) }
			offset += piece.sourceLength.utf8Length
		}

		return startLine(of: node)
	}

	/// Whether the token is the first one on its line.
	internal func startsLine(_ token: TokenSyntax) -> Bool {
		guard let previous = token.previousToken(viewMode: .sourceAccurate)
		else { return true }

		return endLine(of: previous) < startLine(of: token)
	}

	/// Whether the token is the last one on its line.
	internal func endsLine(_ token: TokenSyntax) -> Bool {
		guard let next = token.nextToken(viewMode: .sourceAccurate)
		else { return true }

		return next.tokenKind == .endOfFile || startLine(of: next) > endLine(of: token)
	}

	// MARK: Lines

	/// The text of a 1-based line, or nil outside the file.
	internal func text(ofLine line: Int) -> Substring? {
		lines.indices.contains(line - 1) ? lines[line - 1] : nil
	}

	internal func isBlank(line: Int) -> Bool {
		guard let text = text(ofLine: line) else { return false }
		return text.allSatisfy(\.isWhitespace)
	}

	internal func indentation(ofLine line: Int) -> Substring {
		text(ofLine: line)?.prefix { $0 == " " || $0 == "\t" } ?? ""
	}

	/// The position of a 1-based line and column.
	internal func position(line: Int, column: Int) -> AbsolutePosition {
		converter.position(ofLine: line, column: column)
	}

	fileprivate func protect(lines range: ClosedRange<Int>) {
		protectedLines.formUnion(range)
	}
}

// MARK: - Protected lines

/// Marks the lines inside multiline string literals and block comments.
private final class Protector: SyntaxVisitor {
	private let lines: SourceLines

	init(lines: SourceLines) {
		self.lines = lines
		super.init(viewMode: .sourceAccurate)
	}

	override func visit(_ node: StringLiteralExprSyntax) -> SyntaxVisitorContinueKind {
		if node.openingQuote.tokenKind == .multilineStringQuote {
			let contentStart: Int = lines.startLine(of: node.openingQuote) + 1
			let contentEnd: Int = lines.startLine(of: node.closingQuote) - 1
			if contentStart <= contentEnd { lines.protect(lines: contentStart...contentEnd) }
		}

		return .visitChildren
	}

	override func visit(_ token: TokenSyntax) -> SyntaxVisitorContinueKind {
		protectBlockComments(in: token.leadingTrivia, from: token.position)
		protectBlockComments(in: token.trailingTrivia, from: token.endPositionBeforeTrailingTrivia)
		return .visitChildren
	}

	private func protectBlockComments(
		in trivia: Trivia,
		from start: AbsolutePosition
	) {
		var offset: Int = start.utf8Offset

		for piece in trivia {
			let length: Int = piece.sourceLength.utf8Length
			defer { offset += length }

			switch piece {
			case .blockComment, .docBlockComment:
				let firstLine: Int = lines.line(of: AbsolutePosition(utf8Offset: offset))
				let lastLine: Int = lines.line(of: AbsolutePosition(utf8Offset: offset + length))
				if firstLine < lastLine { lines.protect(lines: (firstLine + 1)...lastLine) }

			default:
				continue
			}
		}
	}
}

// MARK: - Findings at a line

extension Rule {
	/// Emits a finding at a line and column of `tree`, for rules that read lines rather than nodes.
	///
	/// The finding respects the selection and the ignore directives that cover the token at that
	/// position.
	internal func diagnose(
		_ message: Finding.Message,
		line: Int,
		column: Int,
		in tree: SourceFileSyntax,
		lines: SourceLines
	) {
		let position: AbsolutePosition = lines.position(line: line, column: column)
		guard context.selection.overlapsOrTouches(position..<position) else { return }

		let node: Syntax = tree.token(at: position).map(Syntax.init) ?? Syntax(tree)
		guard context.isRuleEnabled(Self.self, node: node) else { return }

		let location: SourceLocation = context.sourceLocationConverter.location(for: position)
		context.findingEmitter.emit(
			message,
			category: RuleBasedFindingCategory(ruleType: Self.self),
			location: Finding.Location(location),
			notes: []
		)
	}
}

// MARK: - Per-rule cache

extension SourceLines {
	/// The lines of the file `node` belongs to, built once per rule instance.
	internal static func of(
		_ node: some SyntaxProtocol,
		cache: inout SourceLines?
	) -> SourceLines {
		if let cache { return cache }

		let tree: SourceFileSyntax = node.root.as(SourceFileSyntax.self) ?? SourceFileSyntax(
			statements: [],
			endOfFileToken: .endOfFileToken()
		)
		let lines: SourceLines = .init(tree)
		cache = lines
		return lines
	}
}

// MARK: - Findings at a position

extension Rule {
	/// Emits a finding at an absolute position of `tree`, such as inside a token's trivia.
	internal func diagnose(
		_ message: Finding.Message,
		at position: AbsolutePosition,
		in tree: SourceFileSyntax,
		lines: SourceLines
	) {
		let location: SourceLocation = lines.converter.location(for: position)
		diagnose(message, line: location.line, column: location.column, in: tree, lines: lines)
	}
}
