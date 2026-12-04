//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format. Ported from the arx-browser StyleChecker.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// Separate an `if` chain's branches consistently: a blank line before every `} else` or before
/// none.
///
/// Guide: if-chain-separation (swift-style control-flow › Vertical whitespace, Switch).
///
/// Format: Adds the missing blank lines, before the `}` of each branch that has none.
/// `autofix:false` (see `Autofix`) keeps the warning and leaves the lines.
///
/// Lint: Reports each `} else` without a blank line before it in a chain where another branch has
/// one.
@_spi(Rules)
public final class IfChainSeparation: SyntaxFormatRule {
	public override class var ruleName: String { "if-chain-separation" }

	public static let summary: String = "Separate an `if` chain's branches consistently: a blank line before every `} else` or before none."

	public static let message: String = "This `} else` has no blank line before it while another branch of the chain has one; "
	+ "an expanded chain separates every branch."

	public override func visit(_ node: SourceFileSyntax) -> SourceFileSyntax {
		let collector: ChainCollector = .init(rule: self, lines: SourceLines(node))
		collector.walk(node)
		guard isRewriting, !collector.braces.isEmpty else { return node }
		return BraceSeparator(rule: self, braces: collector.braces).rewrite(node).as(SourceFileSyntax.self) ?? node
	}

	fileprivate func check(_ node: IfExprSyntax, lines file: SourceLines) -> [TokenSyntax] {
		var elses: [(keyword: TokenSyntax, brace: TokenSyntax, isSeparated: Bool)] = []
		var current: IfExprSyntax? = node

		while let branch = current, let elseKeyword = branch.elseKeyword {
			let brace: TokenSyntax = branch.body.rightBrace
			let braceLine: Int = file.startLine(of: brace)
			elses.append((elseKeyword, brace, file.isBlank(line: braceLine - 1)))
			current = branch.elseBody?.as(IfExprSyntax.self)
		}

		let hasSeparatedBranch: Bool = elses.contains(where: \.isSeparated)
		guard hasSeparatedBranch else { return [] }

		var braces: [TokenSyntax] = []
		for (keyword, brace, isSeparated) in elses where !isSeparated {
			diagnose("\(Self.message)", on: keyword)
			braces.append(brace)
		}
		return braces
	}
}

/// Finds the chains, from their heads: `else if` is an `if` nested in its parent's `else`.
private final class ChainCollector: SyntaxVisitor {
	private let rule: IfChainSeparation
	private let lines: SourceLines
	private(set) var braces: Set<SyntaxIdentifier> = []

	init(
		rule: IfChainSeparation,
		lines: SourceLines
	) {
		self.rule = rule
		self.lines = lines
		super.init(viewMode: .sourceAccurate)
	}

	override func visit(_ node: IfExprSyntax) -> SyntaxVisitorContinueKind {
		let isChainHead: Bool = node.parent?.as(IfExprSyntax.self)?.elseBody?.id != node.id
		guard isChainHead, rule.context.isRuleEnabled(IfChainSeparation.self, node: Syntax(node)) else { return .visitChildren }

		for brace in rule.check(node, lines: lines) where rule.shouldFormat(brace) && rule.autofixes(at: brace) {
			braces.insert(brace.id)
		}
		return .visitChildren
	}
}

/// Puts a blank line before each `}` that closes a branch without one.
private final class BraceSeparator: SyntaxRewriter {
	private let rule: IfChainSeparation
	private let braces: Set<SyntaxIdentifier>

	init(
		rule: IfChainSeparation,
		braces: Set<SyntaxIdentifier>
	) {
		self.rule = rule
		self.braces = braces
		super.init(viewMode: .sourceAccurate)
	}

	override func visit(_ token: TokenSyntax) -> TokenSyntax {
		guard braces.contains(token.id) else { return token }

		var pieces: [TriviaPiece] = Array(token.leadingTrivia)
		guard let last = pieces.lastIndex(where: \.isNewline), case let .newlines(count) = pieces[last], count == 1 else {
			return token
		}
		pieces[last] = .newlines(2)
		return token.with(\.leadingTrivia, Trivia(pieces: pieces))
	}
}
