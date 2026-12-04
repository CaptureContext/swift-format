//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// Examples from closure-attribute-order.md, extension-generic-constraints.md,
// type-on-the-left.md, error-reporting.md, responsibility-names.md, spi-internals.md,
// switch-true.md and weak-captures.md.
//
//===----------------------------------------------------------------------===//

@_spi(Rules) import SwiftFormat
import XCTest
import _SwiftFormatTestSupport

final class TriagedGuideRulesTests: CaptureContextRuleTestCase {
	private func assertFixed(
		_ rule: String,
		_ input: String,
		_ expected: String,
		file: StaticString = #filePath,
		line: UInt = #line
	) {
		XCTAssertEqual(formatted(input, enabling: [rule]), expected, file: file, line: line)
		XCTAssertEqual(formatted(expected, enabling: [rule]), expected, "second pass", file: file, line: line)
		XCTAssertEqual(findings(in: expected, enabling: [rule]).map(\.message.text), [], file: file, line: line)
	}

	private func messages(_ rule: String, _ source: String) -> [String] {
		XCTAssertEqual(formatted(source, enabling: [rule]), source, "warnings don't rewrite")
		return findings(in: source, enabling: [rule]).map(\.message.text)
	}

	// MARK: - closure-attribute-order

	func testClosureAttributesAreOrdered() {
		let rule: String = ClosureAttributeOrder.ruleName
		assertFixed(rule, """
			public func schedule(_ job: @Sendable @escaping () -> Void) {}
			public func enqueue(_ job: @escaping @MainActor @Sendable () -> Void) {}
			public func log(_ message: @escaping @autoclosure () -> String) {}
			public func observe(_ handler: @escaping @Sendable @convention(block) () -> Void) {}
			""", """
			public func schedule(_ job: @escaping @Sendable () -> Void) {}
			public func enqueue(_ job: @escaping @Sendable @MainActor () -> Void) {}
			public func log(_ message: @autoclosure @escaping () -> String) {}
			public func observe(_ handler: @escaping @convention(block) @Sendable () -> Void) {}
			""")
	}

	func testPreferredClosureAttributesStay() {
		assertFixed(ClosureAttributeOrder.ruleName, """
			public func log(_ message: @autoclosure @escaping @Sendable () -> String) {}
			public func enqueue(_ job: sending @escaping @isolated(any) () async -> Void) {}
			public init(@ViewBuilder content: @escaping @MainActor () -> Content) {}
			""", """
			public func log(_ message: @autoclosure @escaping @Sendable () -> String) {}
			public func enqueue(_ job: sending @escaping @isolated(any) () async -> Void) {}
			public init(@ViewBuilder content: @escaping @MainActor () -> Content) {}
			""")
	}

	// MARK: - extension-generic-constraints

	func testSugaredExtendedTypesAreSpelledOut() {
		assertFixed(ExtensionGenericConstraints.ruleName, """
			extension [Tab] {
				internal var pinned: [Tab] { filter(\\.isPinned) }
			}

			extension String? {
				internal var orEmpty: String { self ?? "" }
			}

			extension [Space.ID: [Tab]] {
				internal var tabCount: Int { values.reduce(0) { $0 + $1.count } }
			}

			extension Array<Tab>: Identifiable where Tab: Identifiable {}
			""", """
			extension Array where Element == Tab {
				internal var pinned: [Tab] { filter(\\.isPinned) }
			}

			extension Optional where Wrapped == String {
				internal var orEmpty: String { self ?? "" }
			}

			extension Dictionary where Key == Space.ID, Value == [Tab] {
				internal var tabCount: Int { values.reduce(0) { $0 + $1.count } }
			}

			extension Array: Identifiable where Element == Tab, Tab: Identifiable {}
			""")
	}

	// MARK: - type-on-the-left

	func testTheTypeOnTheRightIsOmitted() {
		assertFixed(TypeOnTheLeft.ruleName, """
			let cardView: CardView = CardView(model: cardModel, style: cardStyle)
			let view: SomeView = SomeView()
			let value: Value = Value.custom(0)
			let manager: SomeManager = SomeManager.init(
				param1: 0,
				param2: "test"
			)
			let edge: Edge = Edge.leading
			""", """
			let cardView: CardView = .init(model: cardModel, style: cardStyle)
			let view: SomeView = .init()
			let value: Value = .custom(0)
			let manager: SomeManager = .init(
				param1: 0,
				param2: "test"
			)
			let edge: Edge = .leading
			""")
	}

	/// Without a type on the left, or with a different one, the right side stays.
	func testOtherRightSidesStay() {
		assertFixed(TypeOnTheLeft.ruleName, """
			let value = Value.custom(0)
			let url: URL? = URL(string: address)
			let shared: Cache = Cache.shared.child
			let count: Int = Int.random(in: 0...9) + 1
			""", """
			let value = Value.custom(0)
			let url: URL? = URL(string: address)
			let shared: Cache = Cache.shared.child
			let count: Int = Int.random(in: 0...9) + 1
			""")
	}

	// MARK: - error-reporting

	func testDroppedErrorsAreReported() {
		let rule: String = ErrorReporting.ruleName
		XCTAssertEqual(messages(rule, """
			try? produceError()
			_ = try? produceError()
			do {
				try produceError()
			} catch {
				print(error)
			}
			do {
				try store.save(record)
			} catch {}
			Task {
				try? await sync.refresh()
			}
			"""), [
			ErrorReporting.droppedTrySummary,
			ErrorReporting.droppedTrySummary,
			ErrorReporting.printingCatchSummary,
			ErrorReporting.emptyCatchSummary,
			ErrorReporting.droppedTrySummary,
		])
	}

	func testHandledErrorsAreNotReported() {
		XCTAssertEqual(messages(ErrorReporting.ruleName, """
			withErrorReporting {
				try produceError()
			}
			let data: Data? = try? Data(contentsOf: url)
			do {
				try store.save(record)
			} catch {
				pendingRecords.append(record)
				reportIssue(error)
			}
			do {
				try store.save(record)
			} catch {
				// Saving again on the next launch is enough.
			}
			"""), [])
	}

	// MARK: - responsibility-names

	func testRoleNamesWithADomainAreReported() {
		XCTAssertEqual(messages(ResponsibilityNames.ruleName, """
			internal final class PaymentManager {}
			internal enum StringHelper {}
			internal final class PaymentProcessor {}
			extension Checkout {
				internal final class Coordinator {}
			}
			internal struct Handler<each Value> {}
			"""), [
			"Name `PaymentManager` after the job it does: `Manager` doesn't say it.",
			"Name `StringHelper` after the job it does: `Helper` doesn't say it.",
		])
	}

	// MARK: - spi-internals

	func testSPINamesAreReported() {
		XCTAssertEqual(messages(SPIInternals.ruleName, """
			@_spi(Extra)
			public func _reduce() {}

			@_spi(Internals)
			public func reduceWithoutObservation() {}

			@_spi(Testing)
			public func resetCache() {}

			@_spi(Internal)
			public func _send() {}

			@_spi(Internals)
			public func _send() {}

			@_spi(Private)
			public func _forceLayoutPass() {}

			public struct Store {
				@_spi(Internals) @_spi(Testing)
				public var _state: State
			}
			"""), [
			"Name the SPI of `_reduce` after who it's for: `Internals`, `Private` or a purpose such as `Testing`, not `Extra`.",
			"Prefix `reduceWithoutObservation` with `_`: it is exposed through `@_spi(Internals)`.",
			"Prefix `resetCache` with `_`: it is exposed through `@_spi(Testing)`.",
			"Name the SPI of `_send` after who it's for: `Internals`, not `Internal`.",
		])
	}

	// MARK: - switch-true

	func testSwitchTrueOverOneValueIsReported() {
		let rule: String = SwitchTrue.ruleName
		XCTAssertEqual(messages(rule, """
			let title: String = switch true {
			case state == .loading: "Loading"
			case state == .failed: "Failed"
			default: "Items"
			}
			"""), ["Every case tests `state`: switch on it directly."])

		XCTAssertEqual(messages(rule, """
			let tint: Color = switch true {
			case isDestructive: .red
			case !isEnabled: .secondary
			default: .primary
			}
			"""), [])
	}

	// MARK: - weak-captures

	func testOptionalSelfOnEveryLineIsReported() {
		let rule: String = WeakCaptures.ruleName
		XCTAssertEqual(findings(in: """
			resource.request().onComplete { [weak self] response in
				self?.updateModel(response)
				self?.render()
			}
			""", enabling: [rule]).map(\.message.text), [WeakCaptures.summary])

		XCTAssertEqual(messages(rule, """
			resource.request().onComplete { [weak self] response in
				guard let self else { return }
				self.updateModel(response)
				self.render()
			}
			viewModel.onChange = { [weak self] in
				self?.reload()
			}
			"""), [])
	}
}
