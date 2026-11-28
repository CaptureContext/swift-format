//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format. Ported from the arx-browser StyleChecker.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// Prefer a `- Parameters` list to individual `- Parameter` entries, even for one parameter.
///
/// Guide: documentation-parameters (swift-style runtime-practices › Comments).
///
/// ```swift
/// /// - Parameter path: The relative path of the file to look for. // ❌
/// ```
///
/// Lint: Reports the comment line. Upstream's `ValidateDocumentationComments` asks for the
/// opposite with one parameter, so the fork turns it off.
@_spi(Rules)
public final class DocumentationParameters: SyntaxLintRule {
	public override class var ruleName: String { "documentation-parameters" }

	internal static let summary: String = "Prefer a `- Parameters` list to individual `- Parameter` entries, even for one parameter."

	public override func visit(_ node: SourceFileSyntax) -> SyntaxVisitorContinueKind {
		let file: SourceLines = .init(node)

		for (index, text) in file.lines.enumerated() where !file.protectedLines.contains(index + 1) {
			let content: Substring = text.drop { $0.isWhitespace }
			guard content.hasPrefix("///") else { continue }

			let entry: Substring = content.dropFirst(3).drop { $0.isWhitespace }
			guard entry.lowercased().hasPrefix("- parameter ") else { continue }

			diagnose(
				"\(Self.summary)",
				line: index + 1,
				column: text.utf8.distance(from: text.startIndex, to: content.startIndex) + 1,
				in: node,
				lines: file
			)
		}

		return .skipChildren
	}
}
