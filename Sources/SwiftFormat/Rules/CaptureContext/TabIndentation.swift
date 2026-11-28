//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format. Ported from the arx-browser StyleChecker.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// Indent with tabs, as `.editorconfig` says.
///
/// Guide: tab-indentation (swift-style fundamentals › Indentation).
///
/// Lines inside multiline strings and block comments hold data or prose and are left alone.
///
/// Lint: Reports the first space in a line's indentation.
///
/// Format: Converts a file's space indentation to tabs when the width of a level can be read from
/// the file: every indented line uses only spaces, and each line is either at an earlier line's
/// level or one step deeper than the line before it, the step being the smallest indentation in
/// the file (2 to 8 spaces). Spaces used to align (`.init(configuration: …,⏎<36 spaces>delegate:
/// …)`), a file mixing tabs and spaces, and a file with a multiline string literal (whose lines
/// keep their spaces, which the closing `"""` is measured against) are reported but not converted.
/// Only when the configured indentation is tabs.
@_spi(Rules)
public final class TabIndentation: SyntaxFormatRule {
	public override class var ruleName: String { "tab-indentation" }

	public static let summary: String = "Indent with tabs, as `.editorconfig` says."

	public override func visit(_ node: SourceFileSyntax) -> SourceFileSyntax {
		let file: SourceLines = .init(node)
		// Each indented line's width in spaces, or -1 for one holding a tab.
		var widths: [Int] = []

		for (index, text) in file.lines.enumerated() {
			let line: Int = index + 1
			guard !file.protectedLines.contains(line), !file.isBlank(line: line) else { continue }

			let leading: Substring = file.indentation(ofLine: line)
			widths.append(leading.contains("\t") ? -1 : leading.count)

			guard let space = leading.firstIndex(of: " ") else { continue }

			diagnose(
				"\(Self.summary)",
				line: line,
				column: text.utf8.distance(from: text.startIndex, to: space) + 1,
				in: node,
				lines: file
			)
		}

		guard
			isRewriting,
			case .tabs(1) = context.configuration.indentation,
			!node.tokens(viewMode: .sourceAccurate).contains(where: { $0.tokenKind == .multilineStringQuote }),
			let step = Self.levelWidth(of: widths)
		else { return node }

		let edits: LayoutEdits = .init(for: node)
		for token in node.tokens(viewMode: .sourceAccurate) {
			var pieces: [TriviaPiece] = []
			var changed: Bool = false
			var afterLineBreak: Bool = token.previousToken(viewMode: .sourceAccurate) == nil

			for piece in token.leadingTrivia.pieces {
				if afterLineBreak, case .spaces(let count) = piece, count % step == 0 {
					pieces.append(.tabs(count / step))
					changed = true
				} else {
					pieces.append(piece)
				}
				afterLineBreak = piece.isLineBreak
			}

			if changed { edits.setLeadingTrivia(Trivia(pieces: pieces), of: token) }
		}

		return edits.apply(to: node)
	}

	/// The number of spaces a level is, when every line steps by it: at an earlier line's level, or
	/// one level deeper than the line before. Nil when a line aligns instead, a line holds a tab
	/// (`-1`), or nothing is indented with spaces.
	private static func levelWidth(of widths: [Int]) -> Int? {
		guard
			!widths.contains(where: { $0 < 0 }),
			let step = widths.filter({ $0 > 0 }).min(),
			(2...8).contains(step)
		else { return nil }

		var levels: [Int] = [0]
		for width in widths {
			if width > levels.last! {
				guard width == levels.last! + step else { return nil }
				levels.append(width)
			} else {
				while let last = levels.last, last > width { levels.removeLast() }
				guard levels.last == width else { return nil }
			}
		}

		return step
	}
}
