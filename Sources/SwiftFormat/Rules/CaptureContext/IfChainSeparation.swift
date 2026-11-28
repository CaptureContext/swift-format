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
/// Lint: Reports each `} else` without a blank line before it in a chain where another branch has
/// one.
@_spi(Rules)
public final class IfChainSeparation: SyntaxLintRule {
	public override class var ruleName: String { "if-chain-separation" }

	internal static let summary: String = "Separate an `if` chain's branches consistently: a blank line before every `} else` or before none."

	internal static let message: String = "This `} else` has no blank line before it while another branch of the chain has one; "
	+ "an expanded chain separates every branch."

	private var lines: SourceLines?

	public override func visit(_ node: IfExprSyntax) -> SyntaxVisitorContinueKind {
		// `else if` is an `if` nested in its parent's else; the chain is checked once, from its head.
		let isChainHead: Bool = node.parent?.as(IfExprSyntax.self)?.elseBody?.id != node.id
		guard isChainHead else { return .visitChildren }

		let file: SourceLines = .of(node, cache: &lines)
		var elses: [(keyword: TokenSyntax, isSeparated: Bool)] = []
		var current: IfExprSyntax? = node

		while let branch = current, let elseKeyword = branch.elseKeyword {
			let braceLine: Int = file.startLine(of: branch.body.rightBrace)
			elses.append((elseKeyword, file.isBlank(line: braceLine - 1)))
			current = branch.elseBody?.as(IfExprSyntax.self)
		}

		let hasSeparatedBranch: Bool = elses.contains(where: \.isSeparated)
		guard hasSeparatedBranch else { return .visitChildren }

		for (keyword, isSeparated) in elses where !isSeparated {
			diagnose("\(Self.message)", on: keyword)
		}

		return .visitChildren
	}
}
