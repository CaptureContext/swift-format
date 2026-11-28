//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format: long lines that break inside a single-line closure.
//
//===----------------------------------------------------------------------===//

@_spi(Rules) import SwiftFormat
import XCTest
import _SwiftFormatTestSupport

final class ClosureLayoutTests: CaptureContextRuleTestCase {
	private let rules: Set<String> = [ArgumentLayout.ruleName, ClosureLayout.ruleName, OperatorLayout.ruleName]

	private func assertClosures(
		_ input: String,
		_ expected: String,
		file: StaticString = #filePath,
		line: UInt = #line
	) {
		XCTAssertEqual(formatted(input, enabling: rules), expected, file: file, line: line)
		XCTAssertEqual(formatted(expected, enabling: rules), expected, "second pass", file: file, line: line)
		XCTAssertEqual(findings(in: expected, enabling: rules).map(\.message.text), [], file: file, line: line)
	}

	private func assertUnchanged(
		_ source: String,
		file: StaticString = #filePath,
		line: UInt = #line
	) {
		assertClosures(source, source, file: file, line: line)
	}

	func testAMappingChainBreaksAfterTheBrace() {
		assertClosures("""
			let snapshot = Snapshot(
				unpinnedTabs: Array(ids[4...]).enumerated().filter { !$0.offset.isMultiple(of: 2) }.map(\\.element)
			)
			""", """
			let snapshot = Snapshot(
				unpinnedTabs: Array(ids[4...]).enumerated().filter {
					!$0.offset.isMultiple(of: 2)
				}.map(\\.element)
			)
			""")
	}

	func testASignatureBreaksAfterIn() {
		assertClosures("""
			sum(0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10) { result in print("the result of the long computation is \\(result)") }
			""", """
			sum(0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10) { result in
				print("the result of the long computation is \\(result)")
			}
			""")
	}

	func testTheOutermostClosureBreaksFirst() {
		assertClosures("""
			let pairs = profiles.compactMap { profile in profile.darkPagesOffSites.map { (profile.id, $0) } }.sorted { $0.0 < $1.0 }
			""", """
			let pairs = profiles.compactMap { profile in
				profile.darkPagesOffSites.map { (profile.id, $0) }
			}.sorted { $0.0 < $1.0 }
			""")
	}

	func testSeveralStatementsGetALineEach() {
		assertClosures("""
			button.onTap { state.isLoading = true; store.send(.reload(fromScratch: true, keepingSelection: false, animated: true)) }
			""", """
			button.onTap {
				state.isLoading = true
				store.send(.reload(
					fromScratch: true,
					keepingSelection: false,
					animated: true
				))
			}
			""")
	}

	func testDeclarativeConfigurationAndShortLinesStay() {
		assertUnchanged("""
			let view = SomeView() { $0
				.backgroundColor(.red)
				.layer.scope { $0
					.cornerRadius(12)
				}
			}
			let short = items.filter { $0.isValid }
			""")
	}

	func testLeftAlone() {
		assertUnchanged(#"""
			guard items.contains(where: { $0.identifier == selectedIdentifier && $0.isVisibleInTheSidebar }) else { return }
			guard !running.contains(where: { $0.bundleURL.map { sameFile($0, application) } == true }) else { throw failure }
			guard let url = state.pending.removeValue(forKey: windowID)
			else { return .run { [engine] _ in await engine.releasePrivateProfile(profileID) } }
			let text: String = "\(items.map { $0.someVeryLongPropertyName.description }.joined(separator: ", and also "))"
			"""#)
	}

	/// A closure written as the last argument breaks like a trailing closure, and the operator
	/// after it then starts its own line.
	func testAClosureAsTheLastArgument() {
		assertClosures("""
			let value = items.reduce(into: [:], { result, item in result[item.identifier] = item.someLongValue }) ?? fallback
			""", """
			let value = items.reduce(into: [:], { result, item in
				result[item.identifier] = item.someLongValue
			})
			?? fallback
			""")
	}
}
