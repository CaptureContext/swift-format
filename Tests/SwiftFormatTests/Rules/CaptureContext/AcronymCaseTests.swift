//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format: acronyms in one case (naming.md).
//
//===----------------------------------------------------------------------===//

@_spi(Rules) @testable import SwiftFormat
import XCTest
import _SwiftFormatTestSupport

final class AcronymCaseTests: CaptureContextRuleTestCase {
	private func suggestion(_ name: String, asType: Bool = false) -> String? {
		AcronymSpelling.suggestion(for: name, asType: asType)
	}

	func testMixedCaseAcronymsAreReported() {
		XCTAssertEqual(suggestion("userId"), "userID")
		XCTAssertEqual(suggestion("isUrlValid"), "isURLValid")
		XCTAssertEqual(suggestion("makeHttpRequest"), "makeHTTPRequest")
		XCTAssertEqual(suggestion("JsonDecoder", asType: true), "JSONDecoder")
	}

	func testWellSpelledNamesPass() {
		for name in ["userID", "isURLValid", "urlString", "id", "url", "html5Parser", "ipv6Host", "webView2", "idx", "makeHTTPRequest"] {
			XCTAssertNil(suggestion(name), name)
		}
		XCTAssertNil(suggestion("JSONDecoder", asType: true))
		XCTAssertNil(suggestion("URLSession", asType: true))
	}

	func testPluralsBrandsAndEscapesPass() {
		for name in ["userIDs", "openURLs", "iOSVersion", "_iOS", "isMacOSAvailable", "macOS15Only", "_internalID", "__url", "extension_"] {
			XCTAssertNil(suggestion(name), name)
		}
	}

	/// From arx-browser: acronyms swift-casification doesn't know are already in one case.
	func testUnknownAcronymsInOneCasePass() {
		for name in ["importCSV", "isPDF", "syncsWithICloud", "packageSHA256", "deltaCSSPixels", "neverStartsATurnWithAnAPIKey", "memoryGB", "html5parser", "isVoidInAnAttendedSession", "onlyHTTPSFeedsCount", "plainHTTPSitesAreNeverRemembered"] {
			XCTAssertNil(suggestion(name), name)
		}
	}

	/// Names that differ in more than case are always-use-lower-camel-case's.
	func testOtherNamingProblemsAreLeftToTheCamelCaseRule() {
		XCTAssertNil(suggestion("user_id"))
		XCTAssertNil(suggestion("UserName"))
		XCTAssertNil(suggestion("URLString"))
	}

	func testFindings() {
		assertLint(
			AcronymCase.self,
			"""
			internal struct 1️⃣JsonFeed {
				internal let 2️⃣userId: String
				internal let userIDs: [String]

				internal func 3️⃣loadUrl(from 4️⃣baseUrl: URL) {}
			}
			""",
			findings: [
				FindingSpec("1️⃣", message: "Rename `JsonFeed` to `JSONFeed`: an acronym keeps one case."),
				FindingSpec("2️⃣", message: "Rename `userId` to `userID`: an acronym keeps one case."),
				FindingSpec("3️⃣", message: "Rename `loadUrl` to `loadURL`: an acronym keeps one case."),
				FindingSpec("4️⃣", message: "Rename `baseUrl` to `baseURL`: an acronym keeps one case."),
			]
		)
	}

	func testItNeverRenames() {
		let source: String = "internal let userId: String = \"\"\n"
		XCTAssertEqual(formatted(source, enabling: [AcronymCase.ruleName]), source)
	}
}
