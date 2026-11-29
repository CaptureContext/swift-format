//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// Every Avoid and Prefer example of closure-types.md.
//
//===----------------------------------------------------------------------===//

@_spi(Rules) import SwiftFormat
import XCTest

final class ClosureTypesTests: CaptureContextRuleTestCase {
	private let rules: Set<String> = [ClosureTypes.ruleName]

	private func assertFormats(_ input: String, _ expected: String, file: StaticString = #filePath, line: UInt = #line) {
		XCTAssertEqual(formatted(input, enabling: rules), expected, file: file, line: line)
		XCTAssertEqual(formatted(expected, enabling: rules), expected, "second pass", file: file, line: line)
	}

	/// Avoid: A long closure type on one line
	func testAvoidALongClosureTypeOnOneLine() {
		assertFormats("""
			public func withObservation(
				operation: @escaping @Sendable @MainActor (Store<State, Action>, ObservationContext, AnyCancellable?) async -> Void
			) {
				___
			}
			""", """
			public func withObservation(
				operation: @escaping @Sendable @MainActor (
					Store<State, Action>,
					ObservationContext,
					AnyCancellable?
				) async -> Void
			) {
				___
			}
			""")
	}

	/// Avoid: Parameters aligned under the opening parenthesis
	func testAvoidParametersAlignedUnderTheOpeningParenthesis() {
		assertFormats("""
			public func withObservation(
				operation: @escaping @Sendable @MainActor (Store<State, Action>,
				                                           ObservationContext) async -> Void
			) {
				___
			}
			""", """
			public func withObservation(
				operation: @escaping @Sendable @MainActor (
					Store<State, Action>,
					ObservationContext
				) async -> Void
			) {
				___
			}
			""")
	}

	/// Avoid: The list closed on the last parameter's line
	func testAvoidTheListClosedOnTheLastParameterSLine() {
		assertFormats("""
			public func withObservation(
				operation: @escaping @Sendable @MainActor (
					Store<State, Action>,
					ObservationContext) async -> Void
			) {
				___
			}
			""", """
			public func withObservation(
				operation: @escaping @Sendable @MainActor (
					Store<State, Action>,
					ObservationContext
				) async -> Void
			) {
				___
			}
			""")
	}

	/// Avoid: Attributes broken away from the parameter list
	func testAvoidAttributesBrokenAwayFromTheParameterList() {
		assertFormats("""
			public func withObservation(
				operation: @escaping
					@Sendable
					@MainActor
					(Store<State, Action>, ObservationContext) async -> Void
			) {
				___
			}
			""", """
			public func withObservation(
				operation: @escaping @Sendable @MainActor (
					Store<State, Action>,
					ObservationContext
				) async -> Void
			) {
				___
			}
			""")
	}

	/// Avoid: The parameter list moved under the attributes
	func testAvoidTheParameterListMovedUnderTheAttributes() {
		assertFormats("""
			public func withObservation(
				operation: @escaping @Sendable @MainActor
				(Store<State, Action>, ObservationContext) async -> Void
			) {
				___
			}
			""", """
			public func withObservation(
				operation: @escaping @Sendable @MainActor (
					Store<State, Action>,
					ObservationContext
				) async -> Void
			) {
				___
			}
			""")
	}

	/// Avoid: The result moved to a line of its own
	func testAvoidTheResultMovedToALineOfItsOwn() {
		assertFormats("""
			public func withObservation(
				operation: @escaping @Sendable @MainActor (Store<State, Action>, ObservationContext)
				async -> Void
			) {
				___
			}
			""", """
			public func withObservation(
				operation: @escaping @Sendable @MainActor (
					Store<State, Action>,
					ObservationContext
				) async -> Void
			) {
				___
			}
			""")
	}

	/// Avoid: A tuple result wrapped without its own list
	func testAvoidATupleResultWrappedWithoutItsOwnList() {
		assertFormats("""
			public func withTransfer(
				operation: @escaping @Sendable (
					TransferRequest,
					TransferSession
				) async throws -> (TransferReceipt,
					TransferMetrics)
			) {
				___
			}
			""", """
			public func withTransfer(
				operation: @escaping @Sendable (
					TransferRequest,
					TransferSession
				) async throws -> (
					TransferReceipt,
					TransferMetrics
				)
			) {
				___
			}
			""")
	}

	/// Prefer: A short closure type on one line
	func testPreferAShortClosureTypeOnOneLine() {
		let source: String = """
			public func observe(
				_ keyPath: KeyPath<State, Bool>,
				onChange: @escaping @Sendable (Bool) -> Void
			) -> Cancellable {
				___
			}
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

	/// Prefer: Parameters on their own lines
	func testPreferParametersOnTheirOwnLines() {
		let source: String = """
			public func withObservation(
				operation: @escaping @Sendable @MainActor (
					Store<State, Action>,
					ObservationContext
				) async -> Void
			) {
				___
			}
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

	/// Prefer: A tuple result wrapped like the parameters
	func testPreferATupleResultWrappedLikeTheParameters() {
		let source: String = """
			public func withTransfer(
				operation: @escaping @Sendable (
					TransferRequest,
					TransferSession
				) async throws -> (
					TransferReceipt,
					TransferMetrics
				)
			) {
				___
			}
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

	/// Prefer: A nested tuple and a long thrown type
	func testPreferANestedTupleAndALongThrownType() {
		let source: String = """
			public func withTransfer(
				operation: @escaping @Sendable (
					TransferRequest,
					TransferSession,
					(
						source: URL,
						destination: URL
					)
				) async throws(
					TransferSessionInterruptedError
				) -> (
					TransferReceipt,
					TransferMetrics
				)
			) {
				___
			}
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

	/// Prefer: A long type that repeats, named once
	func testPreferALongTypeThatRepeatsNamedOnce() {
		let source: String = """
			public typealias TransferOperation = @Sendable (
				TransferRequest,
				TransferSession
			) async throws -> TransferReceipt

			public func withTransfer(
				operation: @escaping TransferOperation
			) {
				___
			}
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

}
