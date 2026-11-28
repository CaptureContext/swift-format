//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// Examples from content/style-guide/swift/pattern-let.md.
//
//===----------------------------------------------------------------------===//

@_spi(Rules) import SwiftFormat
import _SwiftFormatTestSupport

final class PatternLetTests: CaptureContextRuleTestCase {
	private var message: String { PatternLet.summary }

	func testSwitchCases() {
		assertStyleFormatting(
			PatternLet.self,
			input: """
				switch intent {
				case .open(1️⃣let url): return url.absoluteString
				case .search(2️⃣let query, let engine): return engine.url(for: query)
				case .close: return nil
				}
				""",
			expected: """
				switch intent {
				case let .open(url): return url.absoluteString
				case let .search(query, engine): return engine.url(for: query)
				case .close: return nil
				}
				""",
			findings: [
				FindingSpec("1️⃣", message: message),
				FindingSpec("2️⃣", message: message),
			]
		)
	}

	func testIfGuardAndForCase() {
		assertStyleFormatting(
			PatternLet.self,
			input: """
				if case .open(1️⃣let url) = intent {
					open(url)
				}

				guard case .search(2️⃣let query, _) = intent else { return }

				for case .open(3️⃣let url) in intents {
					open(url)
				}
				""",
			expected: """
				if case let .open(url) = intent {
					open(url)
				}

				guard case let .search(query, _) = intent else { return }

				for case let .open(url) in intents {
					open(url)
				}
				""",
			findings: [
				FindingSpec("1️⃣", message: message),
				FindingSpec("2️⃣", message: message),
				FindingSpec("3️⃣", message: message),
			]
		)
	}

	func testPatternsTheCompilerNeedsAreUnchanged() {
		assertStyleUnchanged(
			PatternLet.self,
			"""
			switch intent {
			case .labeled(label, let value): return value
			case .pair(let first, var second): return first + second
			case .some(Self.fallback): return nil
			}
			"""
		)
	}

	func testPreferredShapesAreUnchanged() {
		assertStyleUnchanged(
			PatternLet.self,
			"""
			switch intent {
			case let .open(url): return url.absoluteString
			case let .search(query, engine): return engine.url(for: query)
			case .close: return nil
			}

			if case let .open(url) = intent {
				open(url)
			}

			guard case let .search(query, _) = intent else { return }

			for case let .open(url) in intents {
				open(url)
			}
			"""
		)
	}
}
