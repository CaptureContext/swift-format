//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// `// format:` comments, alongside swift-format's own `swift-format-ignore`. Each file has a set of
// active rules, starting as the rules the configuration turns on, and a stash, starting empty.
// Nothing carries over to other files.
//
//     // format:disable <rules>            remove rules from the active set
//     // format:enable <rules>             add rules, even ones the configuration leaves off
//     // format:stash <rules>              move active rules to the stash, as one stash entry
//     // format:restore <rules>            bring stashed rules back; others are left alone
//     // format:restore last               bring back what the last stash entry took
//     // format:disable:next <rules>       the statement on the next line only
//     // format:enable:this <rules>        …on this line; `:previous` for the previous one
//
// <rules> are rule names separated by spaces or commas, or the keywords `all` (every rule),
// `configured` (rules the configuration turns on) and `active` (rules on at that point). Without
// rules: `disable` and `enable` mean `all`, `stash` means `active`, `restore` means `last`.
//
// A line-scoped directive covers the whole statement or declaration that starts on its line, so
// `disable:next` above a `switch` or `guard` covers all of it. Like `swift-format-ignore`, a rule's
// state applies to a node only when one range covers the whole node.
//
//===----------------------------------------------------------------------===//

import Foundation
import SwiftSyntax

/// The rule states that `format:` comments set across one file.
internal struct DisableDirectives {
	private struct Span {
		let range: SourceRange
		let isEnabled: Bool
	}

	/// States set by `disable`, `enable`, `stash` and `restore`, where they differ from the
	/// configuration.
	private var regions: [String: [Span]] = [:]

	/// States set by `:next`, `:this` and `:previous`, which win over regions.
	private var lines: [String: [Span]] = [:]

	internal init(
		tree: Syntax,
		converter: SourceLocationConverter,
		configuredRules: [String: Bool]
	) {
		var engine: Engine = .init(configuredRules: configuredRules)

		for directive in Self.directives(in: tree, converter: converter) {
			switch directive.command {
			case let .lineScoped(isEnabled, offset):
				let rules: Set<String> = engine.resolve(directive.arguments, default: "all")
				guard let range = Self.statementRange(onLine: directive.line + offset, tree: tree, converter: converter)
				else { continue }

				for rule in rules {
					lines[rule, default: []].append(.init(range: range, isEnabled: isEnabled))
				}

			case let .region(command):
				let changed: [String: Bool] = engine.apply(command, arguments: directive.arguments)
				for (rule, isActive) in changed {
					close(rule, at: directive.position, engine: &engine, converter: converter, isActive: isActive)
				}
			}
		}

		for (rule, start) in engine.runStarts {
			regions[rule, default: []].append(.init(
				range: .init(start: converter.location(for: start), end: converter.location(for: tree.endPosition)),
				isEnabled: engine.active.contains(rule)
			))
		}
	}

	/// The state a rule has across a whole range, or nil when the comments don't set one.
	internal func state(
		of rule: String,
		covering range: SourceRange
	) -> RuleState? {
		for spans in [lines[rule], regions[rule]] {
			if let span = spans?.last(where: { $0.range.covers(range) }) {
				return span.isEnabled ? .enabled : .disabled
			}
		}

		return nil
	}

	/// Whether a comment enables the rule somewhere in the range.
	internal func enables(
		_ rule: String,
		within range: SourceRange
	) -> Bool {
		[lines[rule], regions[rule]].contains { spans in
			spans?.contains { $0.isEnabled && $0.range.overlaps(range) } == true
		}
	}

	/// Records the end of a rule's run in a state other than the configuration's, or the start of
	/// one, when a directive changes the rule.
	private mutating func close(
		_ rule: String,
		at position: AbsolutePosition,
		engine: inout Engine,
		converter: SourceLocationConverter,
		isActive: Bool
	) {
		let differsFromConfiguration: Bool = isActive != engine.configured.contains(rule)

		if differsFromConfiguration {
			if engine.runStarts[rule] == nil { engine.runStarts[rule] = position }
		} else if let start = engine.runStarts.removeValue(forKey: rule) {
			regions[rule, default: []].append(.init(
				range: .init(start: converter.location(for: start), end: converter.location(for: position)),
				isEnabled: !isActive
			))
		}
	}

	// MARK: - State

	private struct Engine {
		let configured: Set<String>
		var known: Set<String>
		var active: Set<String>

		/// Stash entries, oldest first; each holds the rules one `stash` took and are still stashed.
		var stash: [Set<String>] = []

		/// Where each rule's current run in a non-configured state started.
		var runStarts: [String: AbsolutePosition] = [:]

		init(configuredRules: [String: Bool]) {
			self.configured = Set(configuredRules.filter(\.value).keys)
			self.known = Set(configuredRules.keys)
			self.active = configured
		}

		var stashed: Set<String> { stash.reduce(into: []) { $0.formUnion($1) } }

		/// The rules a directive's arguments name.
		mutating func resolve(
			_ arguments: [String],
			default keyword: String
		) -> Set<String> {
			var rules: Set<String> = []

			for argument in arguments.isEmpty ? [keyword] : arguments {
				switch argument {
				case "all": rules.formUnion(known)
				case "configured": rules.formUnion(configured)
				case "active": rules.formUnion(active)
				default:
					let name: String = RuleNames.canonical(argument)
					known.insert(name)
					rules.insert(name)
				}
			}

			return rules
		}

		/// Applies a region command; returns the rules whose state changed and their new state.
		mutating func apply(
			_ command: RegionCommand,
			arguments: [String]
		) -> [String: Bool] {
			let before: Set<String> = active

			switch command {
			case .disable:
				active.subtract(resolve(arguments, default: "all"))

			case .enable:
				active.formUnion(resolve(arguments, default: "all"))

			case .stash:
				let taken: Set<String> = resolve(arguments, default: "active").intersection(active)
				active.subtract(taken)
				if !taken.isEmpty { stash.append(taken) }

			case .restore:
				let restored: Set<String>
				if arguments.isEmpty || arguments == ["last"] {
					restored = stash.popLast() ?? []
				} else {
					var named: Set<String> = []
					for argument in arguments {
						named.formUnion(argument == "all" ? stashed : resolve([argument], default: "all"))
					}
					restored = named.intersection(stashed)
				}

				active.formUnion(restored)
				stash = stash.map { $0.subtracting(restored) }.filter { !$0.isEmpty }
			}

			var changed: [String: Bool] = [:]
			for rule in before.symmetricDifference(active) { changed[rule] = active.contains(rule) }
			return changed
		}
	}

	// MARK: - Parsing

	private enum RegionCommand {
		case disable
		case enable
		case stash
		case restore
	}

	private enum Command {
		case region(RegionCommand)

		/// `disable:` or `enable:` for the line `offset` lines from the comment's.
		case lineScoped(isEnabled: Bool, offset: Int)
	}

	private struct Directive {
		let command: Command
		let arguments: [String]
		let line: Int
		let position: AbsolutePosition
	}

	private static func directives(
		in tree: Syntax,
		converter: SourceLocationConverter
	) -> [Directive] {
		var result: [Directive] = []

		for token in tree.tokens(viewMode: .sourceAccurate) {
			var pieces: [(TriviaPiece, Int)] = []
			var offset: Int = token.position.utf8Offset
			for piece in token.leadingTrivia.pieces {
				pieces.append((piece, offset))
				offset += piece.sourceLength.utf8Length
			}
			offset = token.endPositionBeforeTrailingTrivia.utf8Offset
			for piece in token.trailingTrivia.pieces {
				pieces.append((piece, offset))
				offset += piece.sourceLength.utf8Length
			}

			for (piece, start) in pieces {
				guard case let .lineComment(text) = piece, let (command, arguments) = parse(text) else { continue }
				let position: AbsolutePosition = .init(utf8Offset: start)
				result.append(.init(command: command, arguments: arguments, line: converter.location(for: position).line, position: position))
			}
		}

		return result
	}

	private static func parse(_ text: String) -> (Command, [String])? {
		var body: Substring = text.dropFirst(2).drop(while: \.isWhitespace)
		guard body.hasPrefix("format:") else { return nil }
		body = body.dropFirst("format:".count)

		let word: Substring = body.prefix { !$0.isWhitespace }
		let command: Command

		switch word {
		case "disable": command = .region(.disable)
		case "enable": command = .region(.enable)
		case "stash": command = .region(.stash)
		case "restore": command = .region(.restore)
		case "disable:next": command = .lineScoped(isEnabled: false, offset: 1)
		case "disable:this": command = .lineScoped(isEnabled: false, offset: 0)
		case "disable:previous": command = .lineScoped(isEnabled: false, offset: -1)
		case "enable:next": command = .lineScoped(isEnabled: true, offset: 1)
		case "enable:this": command = .lineScoped(isEnabled: true, offset: 0)
		case "enable:previous": command = .lineScoped(isEnabled: true, offset: -1)
		default: return nil
		}

		let arguments: [String] = body.dropFirst(word.count)
			.split { $0.isWhitespace || $0 == "," }
			.map(String.init)

		return (command, arguments)
	}

	/// A line and the statement or declaration that starts on it.
	private static func statementRange(
		onLine line: Int,
		tree: Syntax,
		converter: SourceLocationConverter
	) -> SourceRange? {
		let lastLine: Int = converter.location(for: tree.endPosition).line
		guard line >= 1, line <= lastLine else { return nil }

		let lineStart: AbsolutePosition = converter.position(ofLine: line, column: 1)
		let nextLineStart: AbsolutePosition = line < lastLine ? converter.position(ofLine: line + 1, column: 1) : tree.endPosition
		var end: AbsolutePosition = max(nextLineStart, lineStart)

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

		return .init(start: converter.location(for: lineStart), end: converter.location(for: end))
	}
}

extension SourceRange {
	fileprivate func covers(_ other: SourceRange) -> Bool {
		start.offset <= other.start.offset && end.offset >= other.end.offset
	}

	fileprivate func overlaps(_ other: SourceRange) -> Bool {
		start.offset <= other.end.offset && other.start.offset <= end.offset
	}
}
