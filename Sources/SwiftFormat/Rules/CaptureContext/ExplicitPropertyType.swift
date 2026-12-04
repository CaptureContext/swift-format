//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format. Ported from the arx-browser StyleChecker.
//
//===----------------------------------------------------------------------===//

import SwiftSyntax

/// Give a property an explicit type, unless a property wrapper or macro decides it or the right
/// side names the type of a configuring call.
///
/// Guide: explicit-property-type (swift-style declarations › General rules).
///
/// ```swift
/// private var canGoForward = false // ❌
/// private var canGoForward: Bool = false // ✅
///
/// // ✅ Declarative configuration names the type on the right side.
/// let someView = SomeView() { $0
/// 	.backgroundColor(.red)
/// }
/// ```
///
/// A local variable may leave its type out, unless its value is a literal: an integer, float,
/// string, boolean, array or dictionary literal doesn't say which type it becomes.
///
/// ```swift
/// let frame = view.frame // ✅
/// let candidates = isPrimeRequired ? primeCandidates : allCandidates // ✅
/// let statuses = try await Product.SubscriptionInfo.status(for: groupID) // ✅
/// let retryCount = 3 // ❌
/// let retryCount: Int = 3 // ✅
/// ```
///
/// Format: Writes the type of a value that is a literal, which is the literal's default type, the
/// one the compiler infers: `Int`, `Double`, `String`, `Bool`, and arrays and dictionaries of them
/// (`[1, 2.5]` is `[Double]`). Empty, regex and mixed literals stay warnings. The `autofix`
/// parameter (see `Autofix`) has two scopes, both on by default: `locals` and `properties`.
///
/// Lint: Reports the property's name. A type the value doesn't spell is the compiler's to infer,
/// not the formatter's.
@_spi(Rules)
public final class ExplicitPropertyType: SyntaxFormatRule {
	public override class var ruleName: String { "explicit-property-type" }

	public static let summary: String = "Give a property an explicit type, unless a property wrapper or macro decides it or the right side names the type of a configuring call."

	public static let localSummary: String = "Give a local set from a literal its type: the literal doesn't say which type it becomes."

	public override func visit(_ node: VariableDeclSyntax) -> DeclSyntax {
		let isLocal: Bool = Self.isLocal(node)
		guard isLocal || node.parent?.is(MemberBlockItemSyntax.self) == true else { return super.visit(node) }

		// The type each binding gets, by index.
		var types: [Int: String] = [:]

		for (index, binding) in node.bindings.enumerated() {
			guard
				binding.typeAnnotation == nil,
				binding.pattern.is(IdentifierPatternSyntax.self),
				let value = binding.initializer?.value
			else { continue }

			if isLocal {
				guard Self.isLiteral(value) else { continue }
				diagnose("\(Self.localSummary)", on: binding.pattern)
			} else {
				if value.as(FunctionCallExprSyntax.self)?.trailingClosure != nil { continue }
				diagnose("\(Self.summary)", on: binding.pattern)
			}

			guard
				let type = Self.literalType(value),
				shouldFormat(binding),
				autofixes(isLocal ? "locals" : "properties", at: binding)
			else { continue }

			types[index] = type
		}

		let visited: DeclSyntax = super.visit(node)
		guard !types.isEmpty, var result = visited.as(VariableDeclSyntax.self) else { return visited }

		result.bindings = PatternBindingListSyntax(result.bindings.enumerated().map { index, binding in
			types[index].map { Self.annotated(binding, with: $0) } ?? binding
		})
		return DeclSyntax(result)
	}

	/// `name = value` as `name: Type = value`, the space before `=` kept after the type.
	private static func annotated(
		_ binding: PatternBindingSyntax,
		with type: String
	) -> PatternBindingSyntax {
		let trailing: Trivia = binding.pattern.trailingTrivia
		return binding
			.with(\.pattern, binding.pattern.with(\.trailingTrivia, []))
			.with(\.typeAnnotation, TypeAnnotationSyntax(
				colon: .colonToken(trailingTrivia: .space),
				type: TypeSyntax(IdentifierTypeSyntax(name: .identifier(type, trailingTrivia: trailing)))
			))
	}

	/// The default type of a literal, the one the compiler infers without context, or nil when the
	/// literal doesn't have one the formatter can name.
	internal static func literalType(_ value: ExprSyntax) -> String? {
		if let prefix = value.as(PrefixOperatorExprSyntax.self), prefix.operator.text == "-" {
			return literalType(prefix.expression).flatMap { ["Int", "Double"].contains($0) ? $0 : nil }
		}
		if value.is(IntegerLiteralExprSyntax.self) { return "Int" }
		if value.is(FloatLiteralExprSyntax.self) { return "Double" }
		if value.is(StringLiteralExprSyntax.self) { return "String" }
		if value.is(BooleanLiteralExprSyntax.self) { return "Bool" }

		if let array = value.as(ArrayExprSyntax.self) {
			guard let element = Self.commonType(array.elements.map(\.expression)) else { return nil }
			return "[\(element)]"
		}

		if let dictionary = value.as(DictionaryExprSyntax.self) {
			guard
				case let .elements(elements) = dictionary.content,
				let key = Self.commonType(elements.map(\.key)),
				let element = Self.commonType(elements.map(\.value))
			else { return nil }
			return "[\(key): \(element)]"
		}

		return nil
	}

	/// The type the literals share, with `Int` widened to `Double` next to a float; nil when they
	/// share none or there are none.
	private static func commonType(_ values: [ExprSyntax]) -> String? {
		let types: [String?] = values.map(literalType)
		guard !types.isEmpty, !types.contains(nil) else { return nil }

		let unique: Set<String> = .init(types.compactMap { $0 })
		if unique.count == 1 { return unique.first }
		if unique == ["Int", "Double"] { return "Double" }
		return nil
	}

	/// A declaration in a function, closure, accessor or `switch` case body, not at file scope.
	private static func isLocal(_ node: VariableDeclSyntax) -> Bool {
		guard
			let item = node.parent?.as(CodeBlockItemSyntax.self),
			let list = item.parent?.as(CodeBlockItemListSyntax.self)
		else { return false }

		return !(list.parent?.is(SourceFileSyntax.self) ?? true)
	}

	/// An integer, float, string, boolean, regex, array or dictionary literal, or a negated number.
	private static func isLiteral(_ value: ExprSyntax) -> Bool {
		if let prefix = value.as(PrefixOperatorExprSyntax.self) {
			return prefix.expression.is(IntegerLiteralExprSyntax.self) || prefix.expression.is(FloatLiteralExprSyntax.self)
		}

		return value.is(IntegerLiteralExprSyntax.self)
			|| value.is(FloatLiteralExprSyntax.self)
			|| value.is(StringLiteralExprSyntax.self)
			|| value.is(BooleanLiteralExprSyntax.self)
			|| value.is(RegexLiteralExprSyntax.self)
			|| value.is(ArrayExprSyntax.self)
			|| value.is(DictionaryExprSyntax.self)
	}
}
