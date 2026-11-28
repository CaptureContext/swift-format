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
//     // format:restore <rules>            bring stashed rules back, and undo their adjustments
//     // format:restore last               undo the last stash or adjust entry
//     // format:adjust <rule> <key>:<value> set a rule parameter, as one stash entry
//     // format:disable:next <rules>       the statement on the next line only
//     // format:disable:next:3 <rules>     …on the next three lines
//     // format:enable:this <rules>        …on this line; `:previous[:N]` for the lines above
//
// Every command takes the `:next`, `:this` and `:previous` scopes, and `:next` and `:previous` a
// line count. A scoped command changes nothing after its lines: `stash:next` turns the active
// rules off there, `restore:next` turns the stashed ones on, `adjust:next` sets the parameter.
//
// <rules> are rule names separated by spaces or commas, or the keywords `all` (every rule),
// `configured` (rules the configuration turns on) and `active` (rules on at that point). Without
// rules: `disable` and `enable` mean `all`, `stash` means `active`, `restore` means `last`.
//
// `adjust` takes a rule name and `key:value` pairs, and more rules after them; `key:default` goes
// back to the configured value. An adjustment holds until `restore` undoes it, or the file ends.
//
// A line-scoped directive covers the whole statement or declaration that starts on each of its
// lines, so `disable:next` above a `switch` or `guard` covers all of it. Like
// `swift-format-ignore`, a rule's state applies to a node only when one range covers the whole
// node. A parameter applies to a node a line-scoped range covers, or else by where the node
// starts.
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

	/// A parameter value from a scoped `adjust`, or nil for the configured value.
	private struct ParameterSpan {
		let range: SourceRange
		let key: String
		let value: String?
	}

	/// Parameter changes from `adjust` and `restore`, by rule, in source order.
	private var parameterChanges: [String: [(offset: Int, key: String, value: String?)]] = [:]

	/// Parameters set by scoped `adjust`, which win over the changes.
	private var lineParameters: [String: [ParameterSpan]] = [:]

	internal init(
		tree: Syntax,
		converter: SourceLocationConverter,
		configuredRules: [String: Bool]
	) {
		var engine: Engine = .init(configuredRules: configuredRules)

		for directive in Self.directives(in: tree, converter: converter) {
			switch directive.command {
			case let .lineScoped(command, lineOffsets):
				let ranges: [SourceRange] = lineOffsets.compactMap { offset in
					Self.statementRange(onLine: directive.line + offset, tree: tree, converter: converter)
				}

				if command == .adjust {
					for (rule, parameters) in Self.adjustments(in: directive.arguments) {
						for range in ranges {
							for (key, value) in parameters {
								lineParameters[rule, default: []].append(.init(range: range, key: key, value: value))
							}
						}
					}
					continue
				}

				let (rules, isEnabled): (Set<String>, Bool) = engine.lineScopedRules(command, arguments: directive.arguments)
				for rule in rules {
					for range in ranges {
						lines[rule, default: []].append(.init(range: range, isEnabled: isEnabled))
					}
				}

			case let .region(command):
				if command == .adjust {
					for (rule, parameters) in Self.adjustments(in: directive.arguments) {
						engine.adjust(rule, parameters)
						for (key, value) in parameters {
							parameterChanges[rule, default: []].append((directive.position.utf8Offset, key, value))
						}
					}
					continue
				}

				let reset: [String: [String]] = engine.parametersReset(by: command, arguments: directive.arguments)
				let changed: [String: Bool] = engine.apply(command, arguments: directive.arguments)
				for (rule, keys) in reset {
					for key in keys {
						parameterChanges[rule, default: []].append((directive.position.utf8Offset, key, engine.parameters[rule]?[key]))
					}
				}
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

	/// The value comments give a rule's parameter for a node over `range`: `.some(nil)` when they
	/// send it back to the configured value, nil when they don't set it.
	internal func parameter(
		_ key: String,
		of rule: String,
		covering range: SourceRange
	) -> String?? {
		if let span = lineParameters[rule]?.last(where: { $0.key == key && $0.range.covers(range) }) {
			return .some(span.value)
		}
		if let change = parameterChanges[rule]?.last(where: { $0.key == key && $0.offset <= range.start.offset }) {
			return .some(change.value)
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

		/// Stash entries, oldest first: the rules one `stash` took that are still stashed, or the
		/// values one `adjust` replaced.
		var stash: [StashEntry] = []

		/// Parameter values `adjust` set, by rule; a missing key has the configured value.
		var parameters: [String: [String: String]] = [:]

		/// Where each rule's current run in a non-configured state started.
		var runStarts: [String: AbsolutePosition] = [:]

		init(configuredRules: [String: Bool]) {
			self.configured = Set(configuredRules.filter(\.value).keys)
			self.known = Set(configuredRules.keys)
			self.active = configured
		}

		var stashed: Set<String> {
			stash.reduce(into: []) { result, entry in
				if case let .rules(rules) = entry { result.formUnion(rules) }
			}
		}

		/// Sets a rule's parameters, keeping what they replace as a stash entry.
		mutating func adjust(
			_ rule: String,
			_ values: [(String, String?)]
		) {
			var previous: [String: String?] = [:]
			for (key, value) in values {
				if previous[key] == nil { previous[key] = .some(parameters[rule]?[key]) }
				parameters[rule, default: [:]][key] = value
			}
			stash.append(.parameters(rule: rule, previous: previous))
		}

		/// The parameters a `restore` puts back, by rule, applied to `parameters`; the stash
		/// entries for them are removed. Must run before `apply`, which handles the rules.
		mutating func parametersReset(
			by command: RegionCommand,
			arguments: [String]
		) -> [String: [String]] {
			guard command == .restore else { return [:] }
			var reset: [String: [String]] = [:]

			if arguments.isEmpty || arguments == ["last"] {
				guard case let .parameters(rule, previous)? = stash.last else { return [:] }
				stash.removeLast()
				for (key, value) in previous {
					parameters[rule, default: [:]][key] = value
					reset[rule, default: []].append(key)
				}
				return reset
			}

			let named: Set<String> = arguments.contains("all")
				? Set(parameters.keys)
				: Set(arguments.map(RuleNames.canonical))
			for rule in named {
				guard let keys = parameters.removeValue(forKey: rule)?.keys else { continue }
				reset[rule] = Array(keys)
			}
			stash.removeAll { entry in
				if case let .parameters(rule, _) = entry { return named.contains(rule) }
				return false
			}
			return reset
		}

		/// The rules a scoped command turns on or off, and which way, without changing the state.
		mutating func lineScopedRules(
			_ command: RegionCommand,
			arguments: [String]
		) -> (Set<String>, Bool) {
			switch command {
			case .disable: return (resolve(arguments, default: "all"), false)
			case .enable: return (resolve(arguments, default: "all"), true)
			case .stash: return (resolve(arguments, default: "active").intersection(active), false)
			case .restore:
				if arguments.isEmpty || arguments == ["last"] {
					for entry in stash.reversed() {
						if case let .rules(rules) = entry { return (rules, true) }
					}
					return ([], true)
				}
				var named: Set<String> = []
				for argument in arguments {
					named.formUnion(argument == "all" ? stashed : resolve([argument], default: "all"))
				}
				return (named.intersection(stashed), true)
			case .adjust: return ([], true)
			}
		}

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
				if !taken.isEmpty { stash.append(.rules(taken)) }

			case .restore:
				let restored: Set<String>
				if arguments.isEmpty || arguments == ["last"] {
					if case let .rules(rules)? = stash.last {
						restored = rules
						stash.removeLast()
					} else {
						restored = []
					}
				} else {
					var named: Set<String> = []
					for argument in arguments {
						named.formUnion(argument == "all" ? stashed : resolve([argument], default: "all"))
					}
					restored = named.intersection(stashed)
				}

				active.formUnion(restored)
				stash = stash.compactMap { entry in
					guard case let .rules(rules) = entry else { return entry }
					let left: Set<String> = rules.subtracting(restored)
					return left.isEmpty ? nil : .rules(left)
				}

			case .adjust:
				break
			}

			var changed: [String: Bool] = [:]
			for rule in before.symmetricDifference(active) { changed[rule] = active.contains(rule) }
			return changed
		}
	}

	// MARK: - Parsing

	private enum StashEntry {
		case rules(Set<String>)

		/// The values an `adjust` replaced, nil for the configured value.
		case parameters(rule: String, previous: [String: String?])
	}

	private enum RegionCommand: String {
		case disable
		case enable
		case stash
		case restore
		case adjust
	}

	private enum Command {
		case region(RegionCommand)

		/// A command for the lines `lineOffsets` from the comment's.
		case lineScoped(RegionCommand, lineOffsets: [Int])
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
		let parts: [Substring] = word.split(separator: ":", omittingEmptySubsequences: false)
		guard let verb = RegionCommand(rawValue: String(parts[0])), parts.count <= 3 else { return nil }
		let command: Command

		if parts.count == 1 {
			command = .region(verb)
		} else {
			var count: Int = 1
			if parts.count == 3 {
				guard let written = Int(parts[2]), written >= 1 else { return nil }
				count = written
			}

			switch parts[1] {
			case "next": command = .lineScoped(verb, lineOffsets: Array(1...count))
			case "previous": command = .lineScoped(verb, lineOffsets: (1...count).map { -$0 })
			case "this" where parts.count == 2: command = .lineScoped(verb, lineOffsets: [0])
			default: return nil
			}
		}

		let arguments: [String] = body.dropFirst(word.count)
			.split { $0.isWhitespace || $0 == "," }
			.map(String.init)

		return (command, arguments)
	}

	/// `adjust` arguments: a rule name, then its `key:value` pairs, then more rules. `default` as a
	/// value is the configured value.
	private static func adjustments(in arguments: [String]) -> [(String, [(String, String?)])] {
		var result: [(String, [(String, String?)])] = []

		for argument in arguments {
			if let colon = argument.firstIndex(of: ":") {
				guard !result.isEmpty else { continue }
				let key: String = String(argument[..<colon])
				let value: String = String(argument[argument.index(after: colon)...])
				result[result.count - 1].1.append((key, value == "default" ? nil : value))
			} else {
				result.append((RuleNames.canonical(argument), []))
			}
		}

		return result.filter { !$0.1.isEmpty }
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
