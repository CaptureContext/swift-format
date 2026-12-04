//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// The `autofix` parameter every fixing CaptureContext rule reads.
//
//===----------------------------------------------------------------------===//

import Foundation
import SwiftSyntax

/// Which of a rule's fixes `format` applies: the rule's `autofix` parameter.
///
/// A fix that is off is still reported; `format` leaves the code as it is. The parameter comes from
/// `ruleParameters` in the configuration and can change for a file or a region with
/// `// format:adjust <rule> autofix:<value>`:
///
/// - `true` or `all`: every fix the rule has. `false` or `none`: none of them.
/// - A comma-separated list of the rule's scopes, such as `struct,enum` for type-layout: only
///   those.
/// - A scope with a `-` in front takes it away: `all,-class`, or `-class` alone, which starts from
///   all.
///
/// Each rule documents its scopes and its default. A rule without scopes reads only `true` and
/// `false`; a list turns it on.
@_spi(Rules)
public struct Autofix: Equatable, Sendable {
	public static let key: String = "autofix"

	private var includesAll: Bool
	private var included: Set<String>
	private var excluded: Set<String>

	public static let all: Self = .init(includesAll: true, included: [], excluded: [])
	public static let none: Self = .init(includesAll: false, included: [], excluded: [])

	/// The parameter's value, or `fallback` when it is unset or empty.
	public init(
		_ value: String?,
		fallback: Self
	) {
		let items: [Substring] = (value ?? "")
			.split(separator: ",")
			.map { $0.trimmingCharacters(in: .whitespaces)[...] }
			.filter { !$0.isEmpty }
		guard !items.isEmpty else {
			self = fallback
			return
		}

		self = .none
		// A list that only takes scopes away starts from all of them.
		if items.allSatisfy({ $0.hasPrefix("-") }) {
			includesAll = true
		}

		for item in items {
			switch item.lowercased() {
			case "true", "all", "yes":
				includesAll = true
				excluded = []

			case "false", "none", "no":
				self = .none

			case let scope where scope.hasPrefix("-"):
				let name: String = String(scope.dropFirst())
				excluded.insert(name)
				included.remove(name)

			case let scope:
				included.insert(scope)
				excluded.remove(scope)
			}
		}
	}

	private init(includesAll: Bool, included: Set<String>, excluded: Set<String>) {
		self.includesAll = includesAll
		self.included = included
		self.excluded = excluded
	}

	/// Whether the fix for `scope` is on; for a rule without scopes, whether any fix is.
	public func includes(_ scope: String? = nil) -> Bool {
		guard let scope = scope?.lowercased() else {
			return includesAll || !included.isEmpty
		}
		if excluded.contains(scope) { return false }
		return includesAll || included.contains(scope)
	}
}

extension Rule {
	/// The rule's `autofix` parameter at `node`, or `fallback` when nothing sets it.
	internal func autofix(
		at node: some SyntaxProtocol,
		fallback: Autofix = .all
	) -> Autofix {
		Autofix(parameter(Autofix.key, at: node), fallback: fallback)
	}

	/// Whether `format` applies the rule's fix for `scope` at `node`.
	internal func autofixes(
		_ scope: String? = nil,
		at node: some SyntaxProtocol,
		fallback: Autofix = .all
	) -> Bool {
		autofix(at: node, fallback: fallback).includes(scope)
	}
}
