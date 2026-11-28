//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format: acronyms in one case (naming.md).
//
//===----------------------------------------------------------------------===//

@_spi(Rules) @testable import SwiftFormat
import Foundation
import XCTest
import _SwiftFormatTestSupport

final class AcronymCaseTests: CaptureContextRuleTestCase {
	private func suggestion(
		_ name: String,
		asType: Bool = false,
		naming: NamingConfiguration = .init()
	) -> String? {
		AcronymSpelling(naming).suggestion(for: name, asType: asType)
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

	/// Names that differ in more than case are prefer-lower-camel-case's.
	func testOtherNamingProblemsAreLeftToTheCamelCaseRule() {
		XCTAssertNil(suggestion("user_id"))
		XCTAssertNil(suggestion("UserName"))
		XCTAssertNil(suggestion("URLString"))
	}

	// MARK: - Brands (naming.md: "A lowercase brand after the first word has two accepted spellings")

	func testBrandsInCapitalsOrAsWrittenPass() {
		for name in ["isIOS", "minimumIOSVersion", "iosVersion", "iOSVersion", "isMacOS", "isMacOSAvailable", "tvOSOnly", "isTVOS"] {
			XCTAssertNil(suggestion(name), name)
		}
	}

	/// The underscored form is prefer-lower-camel-case's to report; acronym-case leaves it.
	func testUnderscoredBrandsAreLeftToTheCamelCaseRule() {
		XCTAssertNil(suggestion("is_iOS"))
		XCTAssertNil(suggestion("minimum_iOSVersion"))
	}

	func testBrandsInMixedCaseAreReported() {
		XCTAssertEqual(suggestion("isIos"), "isIOS")
		XCTAssertEqual(suggestion("minimumIosVersion"), "minimumIOSVersion")
		XCTAssertEqual(suggestion("isMacos"), "isMacOS")
		XCTAssertEqual(suggestion("IosDevice", asType: true), "IOSDevice")
	}

	func testWordsThatContainABrandPass() {
		for name in ["biosVersion", "stopwatchOSLog", "radiosCount", "isIosif"] {
			XCTAssertNil(suggestion(name), name)
		}
	}

	// MARK: - Configured lists

	func testAConfiguredBrandChangesTheResult() {
		var naming: NamingConfiguration = .init()
		XCTAssertNil(suggestion("syncsWithIcloud", naming: naming))

		naming.brands += ["iCloud"]
		XCTAssertEqual(suggestion("syncsWithIcloud", naming: naming), "syncsWithICloud")
		XCTAssertNil(suggestion("syncsWithICloud", naming: naming))
		XCTAssertNil(suggestion("icloudDrive", naming: naming))
		XCTAssertNil(suggestion("iCloudDrive", naming: naming))
	}

	/// `iCloud` and `ICloud` added to the acronym list, as in the user's example, are read as a brand:
	/// swift-casification would write an acronym `ICLOUD`.
	func testMixedCaseEntriesInTheAcronymListAreBrands() {
		var naming: NamingConfiguration = .init()
		naming.acronyms += ["iCloud", "ICloud"]
		XCTAssertEqual(suggestion("syncsWithIcloud", naming: naming), "syncsWithICloud")
		XCTAssertNil(suggestion("syncsWithICloud", naming: naming))
	}

	func testAConfiguredAcronymChangesTheResult() {
		var naming: NamingConfiguration = .init()
		XCTAssertNil(suggestion("exportCsvFile", naming: naming))

		naming.acronyms += ["CSV"]
		XCTAssertEqual(suggestion("exportCsvFile", naming: naming), "exportCSVFile")
		XCTAssertNil(suggestion("csvExporter", naming: naming))
	}

	func testARemovedAcronymIsNoLongerReported() {
		var naming: NamingConfiguration = .init()
		naming.acronyms.removeAll { $0 == "ID" }
		XCTAssertNil(suggestion("userId", naming: naming))
	}

	func testTheConfigurationIsReadFromTheFile() throws {
		let json: String = #"{ "naming": { "acronyms": ["URL", "CSV"], "brands": ["iCloud"] } }"#
		let configuration: Configuration = try JSONDecoder().decode(Configuration.self, from: Data(json.utf8))
		XCTAssertEqual(configuration.naming.acronyms, ["URL", "CSV"])
		XCTAssertEqual(configuration.naming.brands, ["iCloud"])
		XCTAssertEqual(Configuration().naming, NamingConfiguration())

		var output: [Finding] = []
		var enabled: Configuration = configuration
		enabled.rules = enabled.rules.mapValues { _ in false }
		enabled.rules[AcronymCase.ruleName] = true
		try SwiftLinter(configuration: enabled, findingConsumer: { output.append($0) })
			.lint(source: "let syncsWithIcloud = 0\nlet userId = 0\nlet exportCsv = 0\n", assumingFileURL: URL(fileURLWithPath: "A.swift"))
		XCTAssertEqual(output.map(\.message.text), [
			"Rename `syncsWithIcloud` to `syncsWithICloud`: a brand is written as configured, or in capitals.",
			"Rename `exportCsv` to `exportCSV`: an acronym keeps one case.",
		])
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
