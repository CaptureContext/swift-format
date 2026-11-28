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
/// Lint: Reports the first space in a line's indentation. It doesn't format: converting spaces to
/// tabs needs to know how many spaces make a level in that file, and spaces used to align (the
/// Objective-C-style alignment the guide forbids) have no tab equivalent.
@_spi(Rules)
public final class TabIndentation: SyntaxLintRule {
	public override class var ruleName: String { "tab-indentation" }

	internal static let summary: String = "Indent with tabs, as `.editorconfig` says."

	public override func visit(_ node: SourceFileSyntax) -> SyntaxVisitorContinueKind {
		let file: SourceLines = .init(node)

		for (index, text) in file.lines.enumerated() {
			let line: Int = index + 1
			guard !file.protectedLines.contains(line), !file.isBlank(line: line) else { continue }

			let leading: Substring = file.indentation(ofLine: line)
			guard let space = leading.firstIndex(of: " ") else { continue }

			diagnose(
				"\(Self.summary)",
				line: line,
				column: text.utf8.distance(from: text.startIndex, to: space) + 1,
				in: node,
				lines: file
			)
		}

		return .skipChildren
	}
}
