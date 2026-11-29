//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// Every Avoid and Prefer example of spi-internals.md.
//
//===----------------------------------------------------------------------===//

@_spi(Rules) import SwiftFormat
import XCTest

final class SPIInternalsGuideTests: CaptureContextRuleTestCase {
	private let rules: Set<String> = [SPIInternals.ruleName]

	private func assertFormats(_ input: String, _ expected: String, file: StaticString = #filePath, line: UInt = #line) {
		XCTAssertEqual(formatted(input, enabling: rules), expected, file: file, line: line)
		XCTAssertEqual(formatted(expected, enabling: rules), expected, "second pass", file: file, line: line)
	}

	/// Avoid: An SPI with a custom name
	func testAvoidAnSPIWithACustomName() {
		let source: String = """
			@_spi(Private)
			public func _reduce(
				into state: inout State,
				action: Action
			) -> Effect<Action> { ___ }
			"""
		assertFormats(source, """
			@_spi(Private)
			public func _reduce(
				into state: inout State,
				action: Action
			) -> Effect<Action> { ___ }
			""")
		XCTAssertFalse(findings(in: source, enabling: rules).isEmpty)
	}

	/// Avoid: An SPI entry point without an underscore
	func testAvoidAnSPIEntryPointWithoutAnUnderscore() {
		let source: String = """
			@_spi(Internals)
			public func reduceWithoutObservation(
				into state: inout State,
				action: Action
			) -> Effect<Action> { ___ }
			"""
		assertFormats(source, """
			@_spi(Internals)
			public func reduceWithoutObservation(
				into state: inout State,
				action: Action
			) -> Effect<Action> { ___ }
			""")
		XCTAssertFalse(findings(in: source, enabling: rules).isEmpty)
	}

	/// Avoid: An internal mirror of a public API, named like a new one
	func testAvoidAnInternalMirrorOfAPublicAPINamedLikeANewOne() {
		let source: String = """
			extension Store {
				public func send(_ action: Action) { ___ }

				internal func sendWithoutAnimation(_ action: Action) { ___ }
			}
			"""
		assertFormats(source, """
			extension Store {
				public func send(_ action: Action) { ___ }

				internal func sendWithoutAnimation(_ action: Action) { ___ }
			}
			""")
		XCTAssertFalse(findings(in: source, enabling: rules).isEmpty)
	}

	/// Avoid: A helper one step further in, with a single underscore
	func testAvoidAHelperOneStepFurtherInWithASingleUnderscore() {
		let source: String = """
			extension Store {
				@_spi(Internals)
				public func _send(_ action: Action) { ___ }

				internal func _sendImmediately(_ action: Action) { ___ }
			}
			"""
		assertFormats(source, """
			extension Store {
				@_spi(Internals)
				public func _send(_ action: Action) { ___ }

				internal func _sendImmediately(_ action: Action) { ___ }
			}
			""")
		XCTAssertFalse(findings(in: source, enabling: rules).isEmpty)
	}

	/// Prefer: An SPI entry point
	func testPreferAnSPIEntryPoint() {
		let source: String = """
			@_spi(Internals)
			public func _reduce(
				into state: inout State,
				action: Action
			) -> Effect<Action> { ___ }
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

	/// Prefer: SPI storage next to its public accessor
	func testPreferSPIStorageNextToItsPublicAccessor() {
		let source: String = """
			public struct Store {
				@_spi(Internals)
				public var _state: State

				public var state: State { _state }
			}
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

	/// Prefer: An internal mirror of a public API
	func testPreferAnInternalMirrorOfAPublicAPI() {
		let source: String = """
			extension Store {
				public func send(_ action: Action) { ___ }

				internal func _send(_ action: Action) { ___ }
			}
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

	/// Prefer: A helper one step further in
	func testPreferAHelperOneStepFurtherIn() {
		let source: String = """
			extension Store {
				@_spi(Internals)
				public func _send(_ action: Action) { ___ }

				internal func __send(_ action: Action) { ___ }
			}
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

}

final class SPIMirrorEdgeTests: CaptureContextRuleTestCase {
	func testOnlySameSignatureVariantsAreMirrors() {
		let source: String = """
			extension Store {
				public func load(_ page: Int) {}
				internal func loadMore(_ page: Int, count: Int) {}
				internal func loadAll() {}
				internal func loader(_ page: Int) {}
				public func loadFresh(_ page: Int) {}
			}
			"""

		XCTAssertEqual(findings(in: source, enabling: [SPIInternals.ruleName]).map(\.message.text), [])
	}
}
