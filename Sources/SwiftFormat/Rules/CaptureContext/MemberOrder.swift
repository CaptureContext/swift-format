//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// Shared by the rules that order a type's members: type-layout and tca-feature-layout.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// Moves a type's members into order without moving the comments that belong to their place.
///
/// A member's leading trivia has two parts:
///
/// - What belongs to the place: everything up to the member's last blank line, or through its last
///   `// MARK:` comment. A section mark or a comment set off by a blank line describes the place
///   in the type, so it stays where it is.
/// - What belongs to the member: the comments right above it, with no blank line between, and its
///   indentation. They move with it.
///
/// Members in an `#if` block aren't moved: with one among the members, nothing is, and the rules
/// only report.
///
/// Members without a rank keep their place; ranked members are sorted, stably, into the places
/// ranked members had. A place with only a line break before it gets a blank line between groups
/// and keeps a single line break between members of one group that had one.
internal enum MemberOrder {
	/// Whether the members can be moved: none is an `#if` block.
	internal static func canReorder(_ members: MemberBlockItemListSyntax) -> Bool {
		!members.contains { $0.decl.is(IfConfigDeclSyntax.self) }
	}

	/// The members in order, or nil when they already are or can't be moved.
	internal static func ordered(
		_ members: MemberBlockItemListSyntax,
		ranks: [Double?]
	) -> MemberBlockItemListSyntax? {
		guard Self.canReorder(members) else { return nil }

		let items: [MemberBlockItemSyntax] = Array(members)
		precondition(items.count == ranks.count)

		let places: [Int] = ranks.indices.filter { ranks[$0] != nil }
		let sorted: [Int] = places.enumerated()
			.sorted { lhs, rhs in
				let left: Double = ranks[lhs.element]!
				let right: Double = ranks[rhs.element]!
				return left != right ? left < right : lhs.offset < rhs.offset
			}
			.map(\.element)
		guard sorted != places else { return nil }

		// Which member goes to each place.
		var source: [Int] = Array(items.indices)
		for (place, member) in zip(places, sorted) {
			source[place] = member
		}

		var result: [MemberBlockItemSyntax] = []
		for (place, member) in source.enumerated() {
			guard member != place else {
				result.append(items[place])
				continue
			}

			let (placePart, _) = Self.split(items[place].leadingTrivia)
			let (ownPart, memberPart) = Self.split(items[member].leadingTrivia)

			var kept: [TriviaPiece] = placePart
			let isBareBreak: Bool = !kept.contains { $0.isComment }
			if place > 0, isBareBreak {
				let previous: Int = source[place - 1]
				let sameGroup: Bool = ranks[previous] != nil && ranks[previous] == ranks[member]
				let ownBreaks: Int = Self.lineBreaks(ownPart)
				let breaks: Int = sameGroup && ownBreaks == 1 ? 1 : max(2, Self.lineBreaks(placePart))
				kept = [.newlines(breaks)]
			}

			result.append(items[member].with(\.leadingTrivia, Trivia(pieces: kept + memberPart)))
		}

		return MemberBlockItemListSyntax(result)
	}

	/// A member's leading trivia: what belongs to its place, and what belongs to it.
	internal static func split(_ trivia: Trivia) -> (place: [TriviaPiece], member: [TriviaPiece]) {
		let pieces: [TriviaPiece] = Array(trivia)
		var boundary: Int = 0

		// The leading line break, without the indentation after it.
		if let first = pieces.first, first.isNewline {
			boundary = 1
		}

		for (index, piece) in pieces.enumerated() {
			if case let .newlines(count) = piece, count >= 2 {
				boundary = index + 1
			} else if piece.isNewline, Self.previousLineIsBlank(pieces, before: index) {
				boundary = index + 1
			} else if Self.isSectionMark(piece) {
				// Through the line break that ends the mark.
				if let end = pieces[(index + 1)...].firstIndex(where: \.isNewline) {
					boundary = max(boundary, end + 1)
				} else {
					boundary = pieces.count
				}
			}
		}

		return (Array(pieces[..<boundary]), Array(pieces[boundary...]))
	}

	/// Whether the line breaks before `index`, skipping spaces and tabs, end a line too.
	private static func previousLineIsBlank(_ pieces: [TriviaPiece], before index: Int) -> Bool {
		var cursor: Int = index - 1
		while cursor >= 0 {
			switch pieces[cursor] {
			case .spaces, .tabs: cursor -= 1
			case let piece: return piece.isNewline
			}
		}
		return false
	}

	internal static func isSectionMark(_ piece: TriviaPiece) -> Bool {
		guard case let .lineComment(text) = piece else { return false }
		return text.dropFirst(2).drop { $0 == " " }.hasPrefix("MARK:")
	}

	private static func lineBreaks(_ pieces: [TriviaPiece]) -> Int {
		pieces.reduce(0) { count, piece in
			switch piece {
			case let .newlines(n), let .carriageReturns(n), let .carriageReturnLineFeeds(n): count + n
			default: count
			}
		}
	}
}
