//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format. Ported from the arx-browser StyleChecker.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// 120 or more lines in a row with no empty line: the code is probably too condensed to show its
/// paragraphs.
///
/// Guide: dense-span (swift-style control-flow › Vertical whitespace). The guide's rule page sets
/// the length: "A run of 120 lines with none usually hides it."
///
/// Guard lines don't count toward the length, as the guide lets a sequence of simple guards run
/// uninterrupted, wherever it sits. Lines inside multiline strings and block comments don't count.
///
/// Lint: Reports the first line of the span. Where the paragraphs are is for the author to see.
@_spi(Rules)
public final class DenseSpan: SyntaxLintRule {
	public override class var ruleName: String { "dense-span" }

	/// How many lines in a row without an empty line make the rule report.
	public static let length: Int = 120

	internal static let summary: String = "120 or more lines in a row with no empty line: the code is probably too condensed to show its paragraphs."

	public override func visit(_ node: SourceFileSyntax) -> SyntaxVisitorContinueKind {
		let file: SourceLines = .init(node)
		var spanStart: Int? = nil

		for line in 1...(file.lines.count + 1) {
			let isDense: Bool = !file.protectedLines.contains(line) && !file.isBlank(line: line) && line <= file.lines.count

			if isDense {
				if spanStart == nil { spanStart = line }
				continue
			}

			guard let start = spanStart else { continue }
			spanStart = nil

			let spanLength: Int = line - start
			let guardLines: Int = (start..<line).count { index in
				file.text(ofLine: index)?.drop { $0.isWhitespace }.hasPrefix("guard ") == true
			}

			guard spanLength - guardLines >= Self.length else { continue }

			diagnose(
				"\(spanLength) lines in a row with no empty line (\(Self.length) or more): the code is probably too condensed to show its paragraphs.",
				line: start,
				column: 1,
				in: node,
				lines: file
			)
		}

		return .skipChildren
	}
}
