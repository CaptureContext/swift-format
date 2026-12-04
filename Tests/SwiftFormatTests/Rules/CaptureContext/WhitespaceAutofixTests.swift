//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// The fixes of comment-spacing, documentation-parameters and if-chain-separation, and their
// `autofix` switch.
//
//===----------------------------------------------------------------------===//

@_spi(Rules) import SwiftFormat
import XCTest

final class WhitespaceAutofixTests: CaptureContextRuleTestCase {
	private func assertFixes(
		_ rule: String,
		_ input: String,
		_ expected: String,
		file: StaticString = #filePath,
		line: UInt = #line
	) {
		XCTAssertEqual(formatted(input, enabling: [rule]), expected, file: file, line: line)
		XCTAssertEqual(formatted(expected, enabling: [rule]), expected, "second pass", file: file, line: line)
		XCTAssertEqual(findings(in: expected, enabling: [rule]).map(\.message.text), [], "fixed", file: file, line: line)

		let off: String = formatted(input, enabling: [rule]) { $0.ruleParameters = RuleParameters([rule: ["autofix": "false"]]) }
		XCTAssertEqual(off, input, "autofix:false", file: file, line: line)
		XCTAssertFalse(findings(in: input, enabling: [rule]).isEmpty, "still reported", file: file, line: line)
	}

	// MARK: - comment-spacing

	func testCommentSpacingAddsBlankLines() {
		assertFixes(CommentSpacing.ruleName, """
			public struct Panel {
				public var id: UUID
				/// The app's name as the prompt shows it.
				public var name: String
				// MARK: - Actions
				public func open() {
					let request: URLRequest = .init(url: url)
					// The first retry often races the server's own restart.
					retryCount += 1
				}
			}
			""", """
			public struct Panel {
				public var id: UUID

				/// The app's name as the prompt shows it.
				public var name: String

				// MARK: - Actions

				public func open() {
					let request: URLRequest = .init(url: url)

					// The first retry often races the server's own restart.
					retryCount += 1
				}
			}
			""")
	}

	func testCommentSpacingPutsTheBlankLineAboveDirectives() {
		assertFixes(CommentSpacing.ruleName, """
			let value: Int = 1
			// swift-format-ignore: dense-span
			// Explains the next one.
			let other: Int = 2
			""", """
			let value: Int = 1

			// swift-format-ignore: dense-span
			// Explains the next one.
			let other: Int = 2
			""")
	}

	// MARK: - documentation-parameters

	func testParameterEntriesBecomeAList() {
		assertFixes(DocumentationParameters.ruleName, """
			public struct Mover {
				/// Moves a tab to another window.
				///
				/// - Parameter tab: The tab to move.
				/// - parameter window: The window that receives it,
				///   or a new one.
				/// - Returns: Whether it moved.
				public func move(_ tab: Tab, to window: Window) -> Bool { true }
			}
			""", """
			public struct Mover {
				/// Moves a tab to another window.
				///
				/// - Parameters:
				///   - tab: The tab to move.
				///   - window: The window that receives it,
				///     or a new one.
				/// - Returns: Whether it moved.
				public func move(_ tab: Tab, to window: Window) -> Bool { true }
			}
			""")
	}

	func testAnExistingListKeepsTheWarning() {
		let source: String = """
			/// - Parameters:
			///   - tab: The tab to move.
			/// - Parameter window: The window that receives it.
			public func move(_ tab: Tab, to window: Window) {}
			"""

		XCTAssertEqual(formatted(source, enabling: [DocumentationParameters.ruleName]), source)
		XCTAssertEqual(findings(in: source, enabling: [DocumentationParameters.ruleName]).count, 1)
	}

	// MARK: - if-chain-separation

	func testChainBranchesAreAllSeparated() {
		assertFixes(IfChainSeparation.ruleName, """
			func run() {
				if isEditing {
					commit()

				} else if isSelecting {
					select()
				} else if isDragging {
					drop()
					if nested {
						a()

					} else {
						b()
					}
				} else {
					cancel()
				}
			}
			""", """
			func run() {
				if isEditing {
					commit()

				} else if isSelecting {
					select()

				} else if isDragging {
					drop()
					if nested {
						a()

					} else {
						b()
					}

				} else {
					cancel()
				}
			}
			""")
	}
}
