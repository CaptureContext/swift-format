//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// SwiftLint-style disable comments, alongside swift-format's own `swift-format-ignore`:
//
//     // format:disable rule-a rule-b      rules off from here…
//     // format:enable rule-a rule-b       …to here (or to the end of the file)
//     // format:disable:next rule-a        the next line
//     let value = 0 // format:disable:this rule-a
//     // format:disable:previous rule-a    the previous line
//
// Rule names are separated by spaces or commas; `all` means every rule. A line-scoped directive
// covers the whole statement or declaration that starts on its line, so `disable:next` above a
// `switch` or `guard` covers all of it.
//
//===----------------------------------------------------------------------===//

import Foundation
import SwiftSyntax

/// The ranges that `format:` comments turn rules off in.
internal struct DisableDirectives {
	/// Ranges where every rule is off.
	internal private(set) var allRules: [SourceRange] = []

	/// Ranges where a rule is off, by rule name.
	internal private(set) var rules: [String: [SourceRange]] = [:]

	private enum Scope {
		case region(enable: Bool)
		case next
		case this
		case previous
	}

	private struct Directive {
		let scope: Scope
		let rules: [String]
		let line: Int
		let position: AbsolutePosition
	}

	internal init(
		tree: Syntax,
		converter: SourceLocationConverter
	) {
		var directives: [Directive] = []

		for token in tree.tokens(viewMode: .sourceAccurate) {
			var offset: Int = token.position.utf8Offset
			let pieces: [(TriviaPiece, Int)] = token.leadingTrivia.pieces.map { piece in
				defer { offset += piece.sourceLength.utf8Length }
				return (piece, offset)
			}
			offset = token.endPositionBeforeTrailingTrivia.utf8Offset
			let trailing: [(TriviaPiece, Int)] = token.trailingTrivia.pieces.map { piece in
				defer { offset += piece.sourceLength.utf8Length }
				return (piece, offset)
			}

			for (piece, start) in pieces + trailing {
				guard case let .lineComment(text) = piece, let parsed = Self.parse(text) else { continue }
				let position: AbsolutePosition = .init(utf8Offset: start)
				directives.append(.init(scope: parsed.scope, rules: parsed.rules, line: converter.location(for: position).line, position: position))
			}
		}

		// Regions: each `disable` runs to the next `enable` of the same rule, or to the end.
		var open: [String: AbsolutePosition] = [:]
		let end: AbsolutePosition = tree.endPosition

		for directive in directives {
			switch directive.scope {
			case .region(enable: false):
				for rule in directive.rules where open[rule] == nil { open[rule] = directive.position }

			case .region(enable: true):
				for rule in directive.rules {
					guard let start = open.removeValue(forKey: rule) else { continue }
					add(rule, start..<directive.position, converter: converter)
				}

			case .next:
				addLine(directive.line + 1, rules: directive.rules, tree: tree, converter: converter)

			case .this:
				addLine(directive.line, rules: directive.rules, tree: tree, converter: converter)

			case .previous:
				addLine(directive.line - 1, rules: directive.rules, tree: tree, converter: converter)
			}
		}

		for (rule, start) in open { add(rule, start..<end, converter: converter) }
	}

	private mutating func add(
		_ rule: String,
		_ range: Range<AbsolutePosition>,
		converter: SourceLocationConverter
	) {
		let sourceRange: SourceRange = .init(
			start: converter.location(for: range.lowerBound),
			end: converter.location(for: range.upperBound)
		)

		if rule == "all" {
			allRules.append(sourceRange)
		} else {
			rules[rule, default: []].append(sourceRange)
		}
	}

	/// Turns rules off for a line and for the statement or declaration that starts on it.
	private mutating func addLine(
		_ line: Int,
		rules names: [String],
		tree: Syntax,
		converter: SourceLocationConverter
	) {
		let lastLine: Int = converter.location(for: tree.endPosition).line
		guard line >= 1, line <= lastLine else { return }

		let lineStart: AbsolutePosition = converter.position(ofLine: line, column: 1)
		let nextLineStart: AbsolutePosition = line < lastLine ? converter.position(ofLine: line + 1, column: 1) : tree.endPosition
		var end: AbsolutePosition = max(nextLineStart, lineStart)

		// The first token that starts on the line, and the largest node that starts with it.
		if
			let token = tree.token(at: lineStart).flatMap({ token in
				token.positionAfterSkippingLeadingTrivia >= lineStart ? token : token.nextToken(viewMode: .sourceAccurate)
			}),
			token.positionAfterSkippingLeadingTrivia < nextLineStart
		{
			var node: Syntax = Syntax(token)
			while
				let parent = node.parent,
				parent.positionAfterSkippingLeadingTrivia == token.positionAfterSkippingLeadingTrivia,
				!parent.is(CodeBlockItemListSyntax.self),
				!parent.is(MemberBlockItemListSyntax.self),
				!parent.is(SourceFileSyntax.self)
			{
				node = parent
			}
			end = max(end, node.endPosition)
		}

		for name in names { add(name, lineStart..<end, converter: converter) }
	}

	/// The scope and rules of a `format:` comment, or nil when the comment isn't one.
	private static func parse(_ text: String) -> (scope: Scope, rules: [String])? {
		var body: Substring = text.dropFirst(2).drop(while: \.isWhitespace)
		guard body.hasPrefix("format:") else { return nil }
		body = body.dropFirst("format:".count)

		let command: Substring = body.prefix { !$0.isWhitespace }
		let scope: Scope

		switch command {
		case "disable": scope = .region(enable: false)
		case "enable": scope = .region(enable: true)
		case "disable:next": scope = .next
		case "disable:this": scope = .this
		case "disable:previous": scope = .previous
		default: return nil
		}

		let rules: [String] = body.dropFirst(command.count)
			.split { $0.isWhitespace || $0 == "," }
			.map(String.init)

		return (scope, rules.isEmpty ? ["all"] : rules)
	}
}
