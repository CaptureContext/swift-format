//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// Every Avoid and Prefer example of inlinable-public-api.md.
//
//===----------------------------------------------------------------------===//

@_spi(Rules) import SwiftFormat
import XCTest

final class InlinablePublicAPITests: CaptureContextRuleTestCase {
	private let rules: Set<String> = [InlinablePublicAPI.ruleName]

	private func assertFormats(_ input: String, _ expected: String, file: StaticString = #filePath, line: UInt = #line) {
		XCTAssertEqual(formatted(input, enabling: rules), expected, file: file, line: line)
		XCTAssertEqual(formatted(expected, enabling: rules), expected, "second pass", file: file, line: line)
	}

	/// Avoid: A public helper the compiler can't inline
	func testAvoidAPublicHelperTheCompilerCanTInline() {
		let source: String = """
			extension Optional {
				public func or(_ fallback: Wrapped) -> Wrapped {
					self ?? fallback
				}
			}
			"""
		assertFormats(source, """
			extension Optional {
				public func or(_ fallback: Wrapped) -> Wrapped {
					self ?? fallback
				}
			}
			""")
		XCTAssertFalse(findings(in: source, enabling: rules).isEmpty)
	}

	/// Avoid: An inlinable body calling a plain internal method
	func testAvoidAnInlinableBodyCallingAPlainInternalMethod() {
		let source: String = """
			extension Optional {
				@inlinable
				public func or(_ fallback: Wrapped) -> Wrapped {
					_unwrap(or: fallback)
				}

				internal func _unwrap(or fallback: Wrapped) -> Wrapped {
					self ?? fallback
				}
			}
			"""
		assertFormats(source, """
			extension Optional {
				@inlinable
				public func or(_ fallback: Wrapped) -> Wrapped {
					_unwrap(or: fallback)
				}

				@usableFromInline
				internal func _unwrap(or fallback: Wrapped) -> Wrapped {
					self ?? fallback
				}
			}
			""")
		XCTAssertFalse(findings(in: source, enabling: rules).isEmpty)
	}

	/// Avoid: Internal storage behind an inlinable API
	func testAvoidInternalStorageBehindAnInlinableAPI() {
		let source: String = """
			public struct Box<Value> {
				internal var _value: Value

				@inlinable
				public var value: Value { _value }
			}
			"""
		assertFormats(source, """
			public struct Box<Value> {
				@usableFromInline
				internal var _value: Value

				@inlinable
				public var value: Value { _value }
			}
			""")
		XCTAssertFalse(findings(in: source, enabling: rules).isEmpty)
	}

	/// Avoid: A public initializer of a library type
	func testAvoidAPublicInitializerOfALibraryType() {
		let source: String = """
			public struct Box<Value> {
				public var value: Value

				public init(_ value: Value) {
					self.value = value
				}
			}
			"""
		assertFormats(source, """
			public struct Box<Value> {
				public var value: Value

				public init(_ value: Value) {
					self.value = value
				}
			}
			""")
		XCTAssertFalse(findings(in: source, enabling: rules).isEmpty)
	}

	/// Prefer: An inlinable public helper
	func testPreferAnInlinablePublicHelper() {
		let source: String = """
			extension Optional {
				@inlinable
				public func or(_ fallback: Wrapped) -> Wrapped {
					self ?? fallback
				}
			}
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

	/// Prefer: An internal method the inlinable body uses
	func testPreferAnInternalMethodTheInlinableBodyUses() {
		let source: String = """
			extension Optional {
				@inlinable
				public func or(_ fallback: Wrapped) -> Wrapped {
					_unwrap(or: fallback)
				}

				@usableFromInline
				internal func _unwrap(or fallback: Wrapped) -> Wrapped {
					self ?? fallback
				}
			}
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

	/// Prefer: Internal storage the inlinable API reads
	func testPreferInternalStorageTheInlinableAPIReads() {
		let source: String = """
			public struct Box<Value> {
				@usableFromInline
				internal var _value: Value

				@inlinable
				public var value: Value { _value }
			}
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

	/// Prefer: An inlinable initializer
	func testPreferAnInlinableInitializer() {
		let source: String = """
			public struct Box<Value> {
				public var value: Value

				@inlinable
				public init(_ value: Value) {
					self.value = value
				}
			}
			"""
		XCTAssertEqual(formatted(source, enabling: rules), source)
		XCTAssertEqual(findings(in: source, enabling: rules).map(\.message.text), [])
	}

}

final class InlinablePublicAPIScopeTests: CaptureContextRuleTestCase {
	func testOffByDefault() {
		XCTAssertEqual(Configuration().rules[InlinablePublicAPI.ruleName], false)
	}

	func testOpenObjCAndStoredMembersAreLeftOut() {
		let source: String = """
			open class Base {
				open func run() {}
				@objc public func tap() {}
				public var count: Int = 0
				public let name: String = ""
				public func describe() -> String { name }
			}
			"""

		XCTAssertEqual(lines(InlinablePublicAPI.self, in: source), [6])
	}
}
