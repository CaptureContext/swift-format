//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// The naming rules together (naming.md): they report where a name is declared, never where it is
// used, accept a brand in capitals, and can be silenced per site or per file.
//
//===----------------------------------------------------------------------===//

@_spi(Rules) import SwiftFormat
import XCTest
import _SwiftFormatTestSupport

final class NamingRulesTests: CaptureContextRuleTestCase {
	private let naming: Set<String> = [
		AlwaysUseLowerCamelCase.ruleName,
		AcronymCase.ruleName,
		TypeNamesShouldBeCapitalized.ruleName,
	]

	/// `rule name: line` for each finding.
	private func report(_ source: String) -> [String] {
		findings(in: source, enabling: naming).map { "\($0.category): \($0.location?.line ?? 0)" }
	}

	func testTheCamelCaseRuleIsRenamed() {
		XCTAssertEqual(AlwaysUseLowerCamelCase.ruleName, "prefer-lower-camel-case")
		XCTAssertEqual(RuleNames.canonical("always-use-lower-camel-case"), "prefer-lower-camel-case")
		XCTAssertEqual(RuleNames.canonical("AlwaysUseLowerCamelCase"), "prefer-lower-camel-case")
	}

	// MARK: - Declarations only

	func testOnlyTheDeclarationOfABadNameIsReported() {
		XCTAssertEqual(report("""
			let user_name: String = ""
			let userId: String = ""
			struct userProfile {}
			func fetch_user() {}

			print(user_name, userId)
			fetch_user()
			let profile = userProfile()
			if let user_name {}
			guard let userId else { return }
			"""), [
			"prefer-lower-camel-case: 1",
			"acronym-case: 2",
			"type-names-should-be-capitalized: 3",
			"prefer-lower-camel-case: 4",
		])
	}

	/// An API the author doesn't control: calls, members and overrides of it are never reported.
	func testUsesOfAnotherModulesNamesAreNotReported() {
		XCTAssertEqual(report("""
			let session = Vendor.make_session(baseUrl: Vendor.default_url)
			session.load_items(forUserId: id)
			let view = legacyView()

			final class Controller: VendorController {
				override func loadUrl(_ requestUrl: URL) {}
				override var userId: String { "" }
			}
			"""), [])
	}

	// MARK: - Brand forms (naming.md)

	func testABrandInCapitalsIsAccepted() {
		XCTAssertEqual(report("""
			internal var isIOS: Bool
			internal let iosVersion: String
			internal let minimumIOSVersion: String
			"""), [])
	}

	func testTheUnderscoredBrandIsReportedByTheCamelCaseRule() {
		XCTAssertEqual(report("""
			internal var is_iOS: Bool
			internal let minimum_iOSVersion: String
			"""), [
			"prefer-lower-camel-case: 1",
			"prefer-lower-camel-case: 2",
		])
	}

	func testABrandInMixedCaseIsReportedByAcronymCase() {
		XCTAssertEqual(report("""
			var isIos: Bool
			let minimumIosVersion: String
			"""), [
			"acronym-case: 1",
			"acronym-case: 2",
		])
	}

	// MARK: - Silencing

	func testADoubleUnderscoreIsReportedAndSilencedPerSite() {
		XCTAssertEqual(report("private func __send() {}"), ["prefer-lower-camel-case: 1"])
		XCTAssertEqual(report("""
			// format:disable:next prefer-lower-camel-case
			private func __send() {}

			// swift-format-ignore: prefer-lower-camel-case
			private func __receive() {}
			"""), [])
	}

	func testAWholeFileSilence() {
		for header in [
			"// swift-format-ignore-file: prefer-lower-camel-case",
			"// format:disable prefer-lower-camel-case",
			"// swift-format-ignore-file: always-use-lower-camel-case",
		] {
			XCTAssertEqual(report("""
				\(header)

				internal var is_iOS: Bool
				internal let minimum_iOSVersion: String
				internal let userId: String
				"""), ["acronym-case: 5"], header)
		}
	}
}
