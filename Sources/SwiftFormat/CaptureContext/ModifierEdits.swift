//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format.
//
// Rewrites declarations' modifier lists: what explicit-access-control and modifier-order share.
// Rules decide on the attached tree, by declaration ID, and this applies the new lists in one pass.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// The new modifier list for each declaration, by the declaration's ID.
internal final class ModifierEdits {
	/// For each declaration, the list to give it, built from its current one.
	private var lists: [SyntaxIdentifier: (DeclModifierListSyntax) -> DeclModifierListSyntax] = [:]

	internal var isEmpty: Bool { lists.isEmpty }

	internal func set(
		_ decl: some SyntaxProtocol,
		_ transform: @escaping (DeclModifierListSyntax) -> DeclModifierListSyntax
	) {
		lists[decl.id] = transform
	}

	internal func apply(to tree: SourceFileSyntax) -> SourceFileSyntax {
		guard !lists.isEmpty else { return tree }
		return Rewriter(lists: lists).visit(tree)
	}

	/// `modifier` first in the declaration's modifiers, after its attributes, taking over the
	/// leading trivia of what came first.
	internal static func prepending(
		_ modifier: Keyword,
		to modifiers: DeclModifierListSyntax
	) -> DeclModifierListSyntax {
		var added: DeclModifierSyntax = .init(name: .keyword(modifier, trailingTrivia: .space))
		var list: [DeclModifierSyntax] = Array(modifiers)

		if !list.isEmpty {
			added.leadingTrivia = list[0].leadingTrivia
			list[0].leadingTrivia = []
		}

		return DeclModifierListSyntax([added] + list)
	}

	private final class Rewriter: SyntaxRewriter {
		let lists: [SyntaxIdentifier: (DeclModifierListSyntax) -> DeclModifierListSyntax]

		init(lists: [SyntaxIdentifier: (DeclModifierListSyntax) -> DeclModifierListSyntax]) {
			self.lists = lists
			super.init(viewMode: .sourceAccurate)
		}

		override func visit(_ node: StructDeclSyntax) -> DeclSyntax { edit(node, super.visit(node), \.structKeyword) }
		override func visit(_ node: ClassDeclSyntax) -> DeclSyntax { edit(node, super.visit(node), \.classKeyword) }
		override func visit(_ node: EnumDeclSyntax) -> DeclSyntax { edit(node, super.visit(node), \.enumKeyword) }
		override func visit(_ node: ActorDeclSyntax) -> DeclSyntax { edit(node, super.visit(node), \.actorKeyword) }
		override func visit(_ node: ProtocolDeclSyntax) -> DeclSyntax { edit(node, super.visit(node), \.protocolKeyword) }
		override func visit(_ node: ExtensionDeclSyntax) -> DeclSyntax { edit(node, super.visit(node), \.extensionKeyword) }
		override func visit(_ node: TypeAliasDeclSyntax) -> DeclSyntax { edit(node, super.visit(node), \.typealiasKeyword) }
		override func visit(_ node: FunctionDeclSyntax) -> DeclSyntax { edit(node, super.visit(node), \.funcKeyword) }
		override func visit(_ node: VariableDeclSyntax) -> DeclSyntax { edit(node, super.visit(node), \.bindingSpecifier) }
		override func visit(_ node: InitializerDeclSyntax) -> DeclSyntax { edit(node, super.visit(node), \.initKeyword) }
		override func visit(_ node: SubscriptDeclSyntax) -> DeclSyntax { edit(node, super.visit(node), \.subscriptKeyword) }

		/// Gives the visited declaration its new list. When it had no modifiers, the first new one
		/// takes the keyword's leading trivia, so a line break or comment stays in front.
		private func edit<D: DeclSyntaxProtocol & WithModifiersSyntax>(
			_ original: D,
			_ visited: DeclSyntax,
			_ keyword: WritableKeyPath<D, TokenSyntax>
		) -> DeclSyntax {
			guard let transform = lists[original.id], var result = visited.as(D.self) else { return visited }

			let hadModifiers: Bool = !result.modifiers.isEmpty
			var list: DeclModifierListSyntax = transform(result.modifiers)

			if !hadModifiers, var first = list.first {
				first.leadingTrivia = result[keyPath: keyword].leadingTrivia
				list = DeclModifierListSyntax([first] + list.dropFirst())
				result[keyPath: keyword].leadingTrivia = []
			}

			result.modifiers = list
			return DeclSyntax(result)
		}
	}
}

extension DeclModifierSyntax {
	/// `open`, `public`, `package`, `internal`, `fileprivate` or `private`, without `(set)`.
	internal var isAccessLevel: Bool {
		guard detail == nil, case .keyword(let keyword) = name.tokenKind else { return false }
		return [.open, .public, .package, .internal, .fileprivate, .private].contains(keyword)
	}

	/// `private(set)` and the like.
	internal var isSetterAccessLevel: Bool {
		guard detail != nil, case .keyword(let keyword) = name.tokenKind else { return false }
		return [.open, .public, .package, .internal, .fileprivate, .private].contains(keyword)
	}
}
