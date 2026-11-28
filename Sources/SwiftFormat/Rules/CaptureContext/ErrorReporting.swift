//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// Use `withErrorReporting` instead of `try?` or printing in `catch`.
///
/// Guide: error-reporting (swift-style fundamentals › Errors).
///
/// ```swift
/// // ⚠️
/// try? produceError()
/// do { try store.save(record) } catch {}
/// do { try produceError() } catch { print(error) }
///
/// // ✅
/// withErrorReporting { try produceError() }
/// ```
///
/// Reported: a `try?` whose result is dropped (a statement of its own, or `_ = try? …`), an empty
/// `catch` with no comment, and a `catch` that only prints. A `try?` whose value is used
/// (`if let data = try? …`) is a choice the guide leaves open, and isn't reported.
///
/// Lint: Reports, never rewrites: `withErrorReporting` comes from swift-issue-reporting, which a
/// project may not depend on.
@_spi(Rules)
public final class ErrorReporting: SyntaxLintRule {
	public override class var ruleName: String { "error-reporting" }

	public static let droppedTrySummary: String = "Report the error instead of dropping it: `withErrorReporting { try … }`."
	public static let emptyCatchSummary: String = "Report or handle the error instead of an empty `catch`: `reportIssue(error)`."
	public static let printingCatchSummary: String = "Report the error instead of printing it: `reportIssue(error)`."

	public override func visit(_ node: TryExprSyntax) -> SyntaxVisitorContinueKind {
		guard node.questionOrExclamationMark?.tokenKind == .postfixQuestionMark else { return .visitChildren }

		let isStatement: Bool = node.parent?.is(CodeBlockItemSyntax.self) == true
		let isDiscarded: Bool = {
			// `_ = try? …`, folded or not.
			if let infix = node.parent?.as(InfixOperatorExprSyntax.self), infix.rightOperand.id == node.id {
				return infix.leftOperand.is(DiscardAssignmentExprSyntax.self)
			}
			if let list = node.parent?.as(ExprListSyntax.self), list.count == 3, list.last?.id == node.id {
				return list.first?.is(DiscardAssignmentExprSyntax.self) == true
			}
			return false
		}()

		if isStatement || isDiscarded {
			diagnose("\(Self.droppedTrySummary)", on: node.tryKeyword)
		}
		return .visitChildren
	}

	public override func visit(_ node: CatchClauseSyntax) -> SyntaxVisitorContinueKind {
		let body: CodeBlockSyntax = node.body
		let hasComment: Bool = body.rightBrace.leadingTrivia.hasAnyComments || body.leftBrace.trailingTrivia.hasAnyComments

		if body.statements.isEmpty {
			if !hasComment { diagnose("\(Self.emptyCatchSummary)", on: node.catchKeyword) }
			return .visitChildren
		}

		let onlyPrints: Bool = body.statements.allSatisfy { item in
			guard
				let call = item.item.as(FunctionCallExprSyntax.self),
				let name = call.calledExpression.as(DeclReferenceExprSyntax.self)?.baseName.text
			else { return false }
			return ["print", "debugPrint", "NSLog", "dump"].contains(name)
		}

		if onlyPrints { diagnose("\(Self.printingCatchSummary)", on: node.catchKeyword) }
		return .visitChildren
	}
}
