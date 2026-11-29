//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// Every Avoid and Prefer example of generic-declarations.md.
//
//===----------------------------------------------------------------------===//

@_spi(Rules) import SwiftFormat
import XCTest

final class GenericDeclarationsGuideTests: CaptureContextRuleTestCase {
	private let rules: Set<String> = [GenericDeclarations.ruleName, FunctionDeclarations.ruleName]

	private func assertFormats(_ input: String, _ expected: String, file: StaticString = #filePath, line: UInt = #line) {
		XCTAssertEqual(formatted(input, enabling: rules), expected, file: file, line: line)
		XCTAssertEqual(formatted(expected, enabling: rules), expected, "second pass", file: file, line: line)
	}

	/// Avoid: A generic function on one line
	func testAvoidAGenericFunctionOnOneLine() {
		let source: String = """
			internal func identifier<Arg>(_ arg: Arg) -> Output {
				___
			}
			"""
		assertFormats(source, """
			internal func identifier<Arg>(
				_ arg: Arg
			) -> Output {
				___
			}
			""")
		XCTAssertFalse(findings(in: source, enabling: rules).isEmpty)
	}

	/// Avoid: Several arguments on one line
	func testAvoidSeveralArgumentsOnOneLine() {
		let source: String = """
			internal func zip<Arg1, Arg2>(_ arg1: Arg1, _ arg2: Arg2) -> Output {
				___
			}
			"""
		assertFormats(source, """
			internal func zip<Arg1, Arg2>(
				_ arg1: Arg1,
				_ arg2: Arg2
			) -> Output {
				___
			}
			""")
		XCTAssertFalse(findings(in: source, enabling: rules).isEmpty)
	}

	/// Avoid: Complex constraints inside the generic list
	func testAvoidComplexConstraintsInsideTheGenericList() {
		let source: String = """
			internal func merge<Arg1: Equatable & Sendable, Arg2: Equatable & Sendable>(
				_ arg1: Arg1,
				_ arg2: Arg2
			) -> Output {
				___
			}
			"""
		assertFormats(source, """
			internal func merge<Arg1, Arg2>(
				_ arg1: Arg1,
				_ arg2: Arg2
			) -> Output where
				Arg1: Equatable & Sendable,
				Arg2: Equatable & Sendable
			{
				___
			}
			""")
		XCTAssertFalse(findings(in: source, enabling: rules).isEmpty)
	}

	/// Avoid: Constraints split between the list and the where clause
	func testAvoidConstraintsSplitBetweenTheListAndTheWhereClause() {
		let source: String = """
			internal func merge<Arg1: Equatable, Arg2>(
				_ arg1: Arg1,
				_ arg2: Arg2
			) -> Output where Arg2: Equatable & Sendable {
				___
			}
			"""
		assertFormats(source, """
			internal func merge<Arg1, Arg2>(
				_ arg1: Arg1,
				_ arg2: Arg2
			) -> Output where
				Arg1: Equatable,
				Arg2: Equatable & Sendable
			{
				___
			}
			""")
		XCTAssertFalse(findings(in: source, enabling: rules).isEmpty)
	}

	/// Avoid: Generic parameters of a type on one line
	func testAvoidGenericParametersOfATypeOnOneLine() {
		let source: String = """
			internal final class MyComplexCustomView<ComplexCustomDelegate, ComplexCustomDataSource, Content> {}
			"""
		assertFormats(source, """
			internal final class MyComplexCustomView<
				ComplexCustomDelegate,
				ComplexCustomDataSource,
				Content
			> {}
			""")
		XCTAssertFalse(findings(in: source, enabling: rules).isEmpty)
	}

	/// Prefer: One generic parameter, its argument on a new line
	func testPreferOneGenericParameterItsArgumentOnANewLine() {
		let source: String = """
			internal func identifier<Arg>(
				_ arg: Arg
			) -> Output {
				___
			}
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

	/// Prefer: A simple constraint in the generic list
	func testPreferASimpleConstraintInTheGenericList() {
		let source: String = """
			internal func identifier<Arg: Equatable>(
				_ arg: Arg
			) -> Output {
				___
			}
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

	/// Prefer: A short generic list on one line
	func testPreferAShortGenericListOnOneLine() {
		let source: String = """
			internal func zip<Arg1, Arg2>(
				_ arg1: Arg1,
				_ arg2: Arg2
			) -> Output {
				___
			}
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

	/// Prefer: Three one-letter parameters
	func testPreferThreeOneLetterParameters() {
		let source: String = """
			internal func pipe<A, B, C>(
				_ f0: @escaping (A) -> B,
				_ f1: @escaping (B) -> C
			) -> (A) -> C {
				return { a in f1(f0(a)) }
			}
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

	/// Prefer: Longer generic parameters, one per line
	func testPreferLongerGenericParametersOnePerLine() {
		let source: String = """
			internal func connect<
				Upstream,
				Downstream
			>(
				_ upstream: Upstream,
				to downstream: Downstream
			) -> Output {
				___
			}
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

	/// Prefer: Every constraint in the where clause, one per line
	func testPreferEveryConstraintInTheWhereClauseOnePerLine() {
		let source: String = """
			@inlinable
			public static func someFunction<
				Arg1,
				Arg2
			>(
				_ arg1: Arg1,
				_ arg2: Arg2
			) async throws -> Output where
				Arg1: Equatable & Sendable,
				Arg2: Equatable & Sendable
			{
				___
			}
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

	/// Prefer: Generic parameters of a type
	func testPreferGenericParametersOfAType() {
		let source: String = """
			internal final class MyComplexCustomView<
				ComplexCustomDelegate,
				ComplexCustomDataSource,
				Content
			> {}
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

}

final class GenericConstraintEdgeTests: CaptureContextRuleTestCase {
	private let rules: Set<String> = [GenericDeclarations.ruleName, FunctionDeclarations.ruleName]

	func testOneLineGenericFunctionsAndSimpleConstraintsStay() {
		let source: String = """
			internal func id<T>(_ value: T) -> T { value }
			internal func first<C: Collection>(
				in collection: C
			) -> C.Element? {
				collection.first
			}
			internal func pack<each T: Sendable>(_ value: repeat each T) {}
			"""

		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

	func testAnInitializerMovesItsConstraintsToo() {
		let input: String = """
			internal struct Box {
				internal init<Value: Equatable & Sendable>(
					_ value: Value
				) {
					fatalError()
				}
			}
			"""
		let expected: String = """
			internal struct Box {
				internal init<Value>(
					_ value: Value
				) where
					Value: Equatable & Sendable
				{
					fatalError()
				}
			}
			"""

		XCTAssertEqual(formatted(input, enabling: rules), expected)
		XCTAssertEqual(formatted(expected, enabling: rules), expected)
	}
}
