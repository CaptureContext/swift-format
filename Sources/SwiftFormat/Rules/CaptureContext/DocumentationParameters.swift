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
/// Format: Turns each run of `- Parameter name:` entries into a `- Parameters:` list, with
/// continuation lines indented one level further. A comment that already has a `- Parameters:`
/// list keeps its entries and the warning. `autofix:false` (see `Autofix`) turns the rewrite off.
///
/// Lint: Reports the comment line. Upstream's `ValidateDocumentationComments` asks for the
/// opposite with one parameter, so the fork turns it off.
@_spi(Rules)
public final class DocumentationParameters: SyntaxFormatRule {
	public override class var ruleName: String { "documentation-parameters" }

	public static let summary: String = "Prefer a `- Parameters` list to individual `- Parameter` entries, even for one parameter."

	public override func visit(_ node: SourceFileSyntax) -> SourceFileSyntax {
		let file: SourceLines = .init(node)
		var found: Bool = false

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
			found = true
		}

		guard isRewriting, found else { return node }
		return ParameterListRewriter(rule: self).rewrite(node).as(SourceFileSyntax.self) ?? node
	}

	/// `name` and the description of a `- Parameter name: description` line, without `///`.
	internal static func entry(_ text: Substring) -> (name: Substring, description: Substring)? {
		let content: Substring = text.drop { $0 == " " || $0 == "\t" }
		let prefix: String = "- parameter "
		guard content.lowercased().hasPrefix(prefix) else { return nil }

		let rest: Substring = content.dropFirst(prefix.count).drop { $0 == " " }
		guard let colon = rest.firstIndex(of: ":") else { return nil }

		let name: Substring = rest[..<colon]
		guard !name.isEmpty, !name.contains(" ") else { return nil }
		return (name, rest[rest.index(after: colon)...].drop { $0 == " " })
	}

	internal static func isParameterList(_ text: Substring) -> Bool {
		text.drop { $0 == " " || $0 == "\t" }.lowercased().hasPrefix("- parameters:")
	}
}

/// Rewrites the `- Parameter` runs of each documentation comment.
private final class ParameterListRewriter: SyntaxRewriter {
	private let rule: DocumentationParameters

	init(rule: DocumentationParameters) {
		self.rule = rule
		super.init(viewMode: .sourceAccurate)
	}

	override func visit(_ token: TokenSyntax) -> TokenSyntax {
		let pieces: [TriviaPiece] = Array(token.leadingTrivia)
		let docLines: [(index: Int, text: Substring)] = pieces.enumerated().compactMap { index, piece in
			guard case let .docLineComment(text) = piece else { return nil }
			return (index, text.dropFirst(3)[...])
		}
		guard
			docLines.contains(where: { DocumentationParameters.entry($0.text) != nil }),
			!docLines.contains(where: { DocumentationParameters.isParameterList($0.text) }),
			rule.shouldFormat(token),
			rule.autofixes(at: token)
		else { return token }

		var result: [TriviaPiece] = []
		var inRun: Bool = false

		for (index, piece) in pieces.enumerated() {
			guard case let .docLineComment(full) = piece else {
				result.append(piece)
				continue
			}
			let text: Substring = full.dropFirst(3)[...]

			if let entry = DocumentationParameters.entry(text) {
				if !inRun {
					// `- Parameters:` on its own line, indented like the entry.
					let indentation: [TriviaPiece] = index > 0 && pieces[index - 1].isSpaceOrTab ? [pieces[index - 1]] : []
					result.append(.docLineComment("/// - Parameters:"))
					result.append(.newlines(1))
					result.append(contentsOf: indentation)
					inRun = true
				}
				let description: String = entry.description.isEmpty ? "" : " \(entry.description)"
				result.append(.docLineComment("///   - \(entry.name):\(description)"))
			} else if inRun, text.hasPrefix("  ") || text.hasPrefix("\t") {
				// A continuation of the entry above, one level further in.
				result.append(.docLineComment("///  \(text)"))
			} else {
				inRun = false
				result.append(piece)
			}
		}

		return token.with(\.leadingTrivia, Trivia(pieces: result))
	}
}
