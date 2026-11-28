//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// Examples from content/style-guide/swift/ternary-indentation.md.
//
//===----------------------------------------------------------------------===//

@_spi(Rules) import SwiftFormat
import _SwiftFormatTestSupport

final class TernaryIndentationTests: CaptureContextRuleTestCase {
	private func message(_ indentation: Int) -> String {
		"\(TernaryIndentation.summary) The expression starts at an indentation of \(indentation) characters."
	}

	func testBranchesOneTabInUnderAnAssignment() {
		assertStyleFormatting(
			TernaryIndentation.self,
			input: """
				self.siteColorOpacity = siteColorOpacity.isFinite
					1️⃣? min(max(siteColorOpacity, 0), 1)
					2️⃣: Self.defaultSiteColorOpacity
				""",
			expected: """
				self.siteColorOpacity = siteColorOpacity.isFinite
				? min(max(siteColorOpacity, 0), 1)
				: Self.defaultSiteColorOpacity
				""",
			findings: [
				FindingSpec("1️⃣", message: message(0)),
				FindingSpec("2️⃣", message: message(0)),
			]
		)
	}

	func testBranchesOneTabInUnderAReturn() {
		assertStyleFormatting(
			TernaryIndentation.self,
			input: """
				func candidate() -> Int? {
					return isPrimeRequired
						1️⃣? primeCandidates.first
						2️⃣: allCandidates.first
				}
				""",
			expected: """
				func candidate() -> Int? {
					return isPrimeRequired
					? primeCandidates.first
					: allCandidates.first
				}
				""",
			findings: [
				FindingSpec("1️⃣", message: message(1)),
				FindingSpec("2️⃣", message: message(1)),
			]
		)
	}

	func testBranchesAlignedWithSpacesUnderTheCondition() {
		assertStyleFormatting(
			TernaryIndentation.self,
			input: """
				let value = condition
				            1️⃣? true
				            2️⃣: false
				""",
			expected: """
				let value = condition
				? true
				: false
				""",
			findings: [
				FindingSpec("1️⃣", message: message(0)),
				FindingSpec("2️⃣", message: message(0)),
			]
		)
	}

	func testBranchesAtDifferentIndentation() {
		assertStyleFormatting(
			TernaryIndentation.self,
			input: """
				let title = isEditing
				? "Done"
					1️⃣: "Edit"
				""",
			expected: """
				let title = isEditing
				? "Done"
				: "Edit"
				""",
			findings: [FindingSpec("1️⃣", message: message(0))]
		)
	}

	func testBranchContinuationLinesMoveWithTheirOperator() {
		assertStyleFormatting(
			TernaryIndentation.self,
			input: """
				func candidates() -> [Int] {
					return isPrimeRequired
						1️⃣? primeCandidates
							.filter(isValid)
						2️⃣: allCandidates
							.filter(isValid)
				}
				""",
			expected: """
				func candidates() -> [Int] {
					return isPrimeRequired
					? primeCandidates
						.filter(isValid)
					: allCandidates
						.filter(isValid)
				}
				""",
			findings: [
				FindingSpec("1️⃣", message: message(1)),
				FindingSpec("2️⃣", message: message(1)),
			]
		)
	}

	func testBranchWithAMultilineStringIsReportedButNotMoved() {
		assertFormatting(
			TernaryIndentation.self,
			input: #"""
				let text = isLong
					1️⃣? """
					long
					"""
				: "short"
				"""#,
			expected: #"""
				let text = isLong
					? """
					long
					"""
				: "short"
				"""#,
			findings: [FindingSpec("1️⃣", message: message(0))]
		)
	}

	func testPreferredShapesAreUnchanged() {
		assertStyleUnchanged(
			TernaryIndentation.self,
			"""
			func examples() -> Int? {
				self.siteColorOpacity = siteColorOpacity.isFinite
				? min(max(siteColorOpacity, 0), 1)
				: Self.defaultSiteColorOpacity

				let value = condition ? true : false

				return isPrimeRequired
				? (isRandom ? primeCandidates.randomElement() : primeCandidates.first)
				: (isRandom ? allCandidates.randomElement() : allCandidates.first)
			}
			"""
		)
	}
}
