//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
//===----------------------------------------------------------------------===//

import Foundation
import SwiftSyntax

/// Every declaration in production code says its access level, `internal` included.
///
/// Guide: explicit-access-control (swift-style declarations › General rules).
///
/// ```swift
/// // ❌
/// internal struct Profile {
/// 	var name: String
/// 	private(set) var count: Int = 0
/// }
///
/// // ✅
/// internal struct Profile {
/// 	internal var name: String
/// 	internal private(set) var count: Int = 0
/// }
/// ```
///
/// Checked: types, protocols, type aliases, functions, variables, initializers and subscripts at
/// file scope and as members of types and extensions. Left alone, as the page says: enum cases,
/// local declarations (anything inside a function, closure or accessor body), protocol
/// requirements and the `extension` keyword itself. Tests (files that import a test library, or
/// under a `Tests` directory), scripts (files with top-level statements, `main.swift`) and
/// `Package.swift` may leave access control out.
///
/// Format: Writes `internal`, the level the declaration already has, first among its modifiers.
/// In an extension that states a level (`public extension`, `private extension`) a member's level
/// is the extension's, not `internal`, so it is reported but not written.
@_spi(Rules)
public final class ExplicitAccessControl: SyntaxFormatRule {
	public override class var ruleName: String { "explicit-access-control" }

	public static let summary: String = "Write the access level: `internal`."

	public static let extensionSummary: String = "Write the access level this member takes from its extension."

	public override func visit(_ node: SourceFileSyntax) -> SourceFileSyntax {
		setImportsAnyTestLibrary(context: context, sourceFile: node)
		let fileName: String = context.fileURL.lastPathComponent
		let isInTests: Bool = context.fileURL.pathComponents.dropLast().contains { $0 == "Tests" || $0.hasSuffix("Tests") }
		// Top-level statements make a file a script (or `main.swift`).
		let isScript: Bool = node.statements.contains { item in
			if case .decl = item.item { return false }
			return true
		}
		guard
			context.importsAnyTestLibrary != .importsATestLirary,
			!isInTests,
			!isScript,
			fileName != "Package.swift",
			fileName != "main.swift"
		else { return node }

		let collector: ExplicitAccessControlCollector = .init(rule: self)
		collector.walk(node)
		return isRewriting ? collector.edits.apply(to: node) : node
	}
}

private final class ExplicitAccessControlCollector: SyntaxVisitor {
	let rule: ExplicitAccessControl
	let edits: ModifierEdits = .init()

	init(rule: ExplicitAccessControl) {
		self.rule = rule
		super.init(viewMode: .sourceAccurate)
	}

	override func visit(_ node: StructDeclSyntax) -> SyntaxVisitorContinueKind { check(node, node.structKeyword) }
	override func visit(_ node: ClassDeclSyntax) -> SyntaxVisitorContinueKind { check(node, node.classKeyword) }
	override func visit(_ node: EnumDeclSyntax) -> SyntaxVisitorContinueKind { check(node, node.enumKeyword) }
	override func visit(_ node: ActorDeclSyntax) -> SyntaxVisitorContinueKind { check(node, node.actorKeyword) }
	override func visit(_ node: ProtocolDeclSyntax) -> SyntaxVisitorContinueKind { check(node, node.protocolKeyword) }
	override func visit(_ node: TypeAliasDeclSyntax) -> SyntaxVisitorContinueKind { check(node, node.typealiasKeyword) }
	override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind { check(node, node.funcKeyword) }
	override func visit(_ node: VariableDeclSyntax) -> SyntaxVisitorContinueKind { check(node, node.bindingSpecifier) }
	override func visit(_ node: InitializerDeclSyntax) -> SyntaxVisitorContinueKind { check(node, node.initKeyword) }
	override func visit(_ node: SubscriptDeclSyntax) -> SyntaxVisitorContinueKind { check(node, node.subscriptKeyword) }

	// Bodies hold local declarations, which take no level, and protocol members are requirements.
	override func visit(_ node: CodeBlockSyntax) -> SyntaxVisitorContinueKind { .skipChildren }
	override func visit(_ node: ClosureExprSyntax) -> SyntaxVisitorContinueKind { .skipChildren }
	override func visit(_ node: AccessorBlockSyntax) -> SyntaxVisitorContinueKind { .skipChildren }

	private func check(
		_ node: some DeclSyntaxProtocol & WithModifiersSyntax,
		_ keyword: TokenSyntax
	) -> SyntaxVisitorContinueKind {
		// Members of a protocol are requirements; the protocol's own members are skipped below.
		guard
			rule.shouldFormat(node),
			!node.modifiers.contains(where: \.isAccessLevel),
			let scope = Self.scope(of: node)
		else { return node.is(ProtocolDeclSyntax.self) ? .skipChildren : .visitChildren }

		switch scope {
		case .defaultInternal:
			rule.diagnose("\(ExplicitAccessControl.summary)", on: node.modifiers.first?.name ?? keyword)
			edits.set(node) { ModifierEdits.prepending(.internal, to: $0) }
		case .extensionLevel:
			rule.diagnose("\(ExplicitAccessControl.extensionSummary)", on: node.modifiers.first?.name ?? keyword)
		}

		return node.is(ProtocolDeclSyntax.self) ? .skipChildren : .visitChildren
	}

	private enum Scope {
		/// The declaration is `internal` unless it says otherwise.
		case defaultInternal

		/// A member of an extension that states a level, which it takes.
		case extensionLevel
	}

	/// Where the declaration is, for what its unwritten level is; nil where it takes none.
	private static func scope(of node: some SyntaxProtocol) -> Scope? {
		var ancestor: Syntax? = node.parent

		while let current = ancestor {
			if current.is(SourceFileSyntax.self) { return .defaultInternal }

			if current.is(MemberBlockSyntax.self) {
				guard let owner = current.parent else { return nil }
				if owner.is(ProtocolDeclSyntax.self) { return nil }
				if let extensionDecl = owner.as(ExtensionDeclSyntax.self) {
					return extensionDecl.modifiers.contains(where: \.isAccessLevel) ? .extensionLevel : .defaultInternal
				}
				return .defaultInternal
			}

			if current.is(CodeBlockSyntax.self) || current.is(ClosureExprSyntax.self) || current.is(AccessorBlockSyntax.self) {
				return nil
			}

			ancestor = current.parent
		}

		return nil
	}
}
