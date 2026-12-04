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

	/// Avoid: A custom name that says nothing about the API
	func testAvoidACustomNameThatSaysNothingAboutTheAPI() {
		let source: String = """
			@_spi(Extra)
			public func _update(
				_ state: inout State,
				action: Action
			) { ___ }
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertFalse(findings(in: source, enabling: rules).isEmpty)
	}

	/// Avoid: An SPI entry point without an underscore
	func testAvoidAnSPIEntryPointWithoutAnUnderscore() {
		let source: String = """
			@_spi(Internals)
			public func updateWithoutObservation(
				_ state: inout State,
				action: Action
			) { ___ }
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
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
		XCTAssertEqual(formatted(source, enabling: rules), source)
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
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertFalse(findings(in: source, enabling: rules).isEmpty)
	}

	/// Prefer: An SPI entry point
	func testPreferAnSPIEntryPoint() {
		let source: String = """
			@_spi(Internals)
			public func _update(
				_ state: inout State,
				action: Action
			) { ___ }
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

	/// Prefer: An unstable workaround for our own libraries
	func testPreferAnUnstableWorkaroundForOurOwnLibraries() {
		let source: String = """
			@_spi(Private)
			public func _forceLayoutPass() { ___ }
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

	/// Prefer: A capability for tests
	func testPreferACapabilityForTests() {
		let source: String = """
			@_spi(Testing)
			public func _resetCache() { ___ }
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

	/// Prefer: One declaration behind two SPIs
	func testPreferOneDeclarationBehindTwoSPIs() {
		let source: String = """
			@_spi(Internals)
			@_spi(Testing)
			public var _pendingActions: [Action] { ___ }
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
