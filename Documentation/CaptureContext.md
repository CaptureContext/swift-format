# CaptureContext fork

This fork of [swift-format](https://github.com/swiftlang/swift-format) enforces the CaptureContext
swift-style guide (`capturecontext-utils-frontend/content/style-guide/swift/`, one page per rule).
The guide decides layout by visual weight and keeps the author's blank-line grouping, which
swift-format's line-width printer can't express. So the fork keeps swift-format's frame (rule
protocols, generated pipeline, configuration, findings, ignore directives, CLI, test harness) and
bypasses the printer.

## How the fork relates to the guide

Every rule follows these.

- The guide's text and examples are the reference for the tool, never the other way round. Notes
  in the guide that mention tool thresholds are implementation details, not reference.
- Requirement: `format` never produces output the guide calls wrong.
- Goal, not requirement: leave contextually correct code shaped with intent alone. Such code can
  use the `format:disable` and `format:stash` comments.
- Some judgement rules are formalized into thresholds, so they are likely to be triggered. A
  threshold is a pick, not the rule.
- Per rule, when it can't guarantee guide-correct output: keep the autofix if conflicts are rare
  and the automation is useful; make it a warning if the ratio of conflicts to improvements isn't
  good enough; don't support it if it is very context-dependent (logical code grouping, for
  example).
- Warnings never fail validation; they point a person or agent at the file to adjust.

## How layout works

`Configuration.usePrettyPrinter` (default `false` here, `true` upstream) decides whether output goes
through `PrettyPrinter`. With it off:

- `format` writes the tree the format rules produce. Code no rule touched comes out byte for byte as
  it was written.
- `lint` skips the printer's whitespace findings.
- Layout rules edit trivia only where they own it. Each one collects edits while it reads the
  original, attached tree, then applies them in one pass (`Sources/SwiftFormat/CaptureContext/`).

The printer files are untouched and still built. Upstream tests keep using the printer through
`Configuration.forTesting`.

Defaults follow the guide's `.editorconfig`: tabs, shown two columns wide.

A `rules` object in `.swift-format` overrides the defaults rule by rule: a rule it doesn't list
keeps its default state (upstream reads the object as the complete set).

CaptureContext rules use the guide's kebab-case ids as their configuration names and in findings:
`warning: [ternary-indentation] …`. Upstream rules keep their type names.

## The guide's 49 rules

| Guide rule | Status | Rule |
| --- | --- | --- |
| attribute-own-line | format | `attribute-own-line` |
| attributed-declaration-spacing | format | `attributed-declaration-spacing` |
| guard-condition-on-keyword-line | format | `guard-condition-on-keyword-line` |
| guard-trivial-else-block | format | `guard-trivial-else-block` (measured, see Guard layout) |
| guard-two-line | format | `guard-two-line` (measured) |
| guard-complex-else-block | format | `guard-complex-else-block` (measured) |
| guard-split-else-block | format | `guard-split-else-block` |
| pattern-let | format | `pattern-let` |
| swiftui-state-qualified | format | `swiftui-state-qualified` |
| switch-case-separation | format | `switch-case-separation` |
| switch-case-layout | format | `switch-case-layout` |
| ternary-indentation | format | `ternary-indentation` |
| trailing-operator | format | `trailing-operator` (operators that end a line), `operator-layout` (chains with a multiline operand) |
| type-sugar | format | `UseShorthandTypeNames` (upstream); `var x: Optional<T>` with no initial value is a warning only, since `T?` adds an implicit `= nil` |
| read-only-properties | format | `UseSingleLinePropertyGetter` (upstream, patched): omits `get` in properties and subscripts, one line when it fits the preferred line limit |
| comments | format, partly | `UseTripleSlashForDocumentationComments` and `NoBlockComments` (upstream, patched to turn `/* */` into `//`); "why, not what" is not checkable |
| argument-alignment | format | `argument-alignment` (Objective-C shape), `argument-layout` (measured) |
| comment-spacing | format | `comment-spacing`: adds a blank line before a comment that follows code, and after a section mark; the blank line goes above the directives right over a comment |
| dense-span | lint | `dense-span` |
| documentation-parameters | format | `documentation-parameters`: turns `- Parameter` entries into a `- Parameters:` list; a comment that already has one keeps the warning |
| explicit-property-type | format, partly | `explicit-property-type`: properties without a type; locals only when set from a literal (a ternary, a variable, a member or a call may infer). Writes a literal's default type (`Int`, `Double`, `String`, `Bool`, arrays and dictionaries of them); the rest are warnings |
| function-declarations | format | `function-declarations`: two or more parameters one per line, except up to three with one-to-three-character names; `argument-alignment` (Objective-C shape) |
| if-chain-separation | format | `if-chain-separation`: adds the missing blank lines before `} else` once one branch of the chain has one |
| if-expression-assignment | lint | `if-expression-assignment` |
| if-multiline-conditions | lint | `if-multiline-conditions` |
| naming | lint, partly | `acronym-case`, `prefer-lower-camel-case`, `type-names-should-be-capitalized`; warnings only, at declarations only |
| tab-indentation | format, partly | `tab-indentation` (converts when a file's level width is clear), `trailing-whitespace`, `final-newline` |
| ternary-nesting | lint | `ternary-nesting`: an unparenthesized nested ternary, and three levels with or without parentheses |
| closure-attribute-order | format | `closure-attribute-order`: reorders type attributes, which means nothing to the compiler |
| closure-types | format | `closure-types`: attributes, parameter list, effects and result joined on one line when the type fits on it; a list that doesn't fit or is wrapped in part gets one element per line, and so does a tuple result; runs after the signature and call layout |
| error-reporting | lint | `error-reporting`: a dropped `try?`, an empty `catch`, a `catch` that only prints; warning, since `withErrorReporting` is a dependency |
| explicit-access-control | format | `explicit-access-control`: writes `internal` where it is the default; members of a `public`/`private` extension are a warning |
| explicit-self | format, partly | `explicit-self`: removes `self.` in a struct's methods and computed properties when nothing in the function declares the name; adds `self.` to a bare assignment target in a method that calls `super` or in a class initializer when the type declares that property in the file, and warns on the other names (a member can't be told from a global or an inherited property); elsewhere the project's convention, not checked |
| extension-generic-constraints | format | `extension-generic-constraints`: `extension [Tab]` → `extension Array where Element == Tab` |
| function-references | lint, opt-in fix | `function-references`: a closure whose body is one call to a type's initializer or static function, taking the closure's parameters in order; the rewrite can change the overload picked, and a call on an instance captures it. The `nullary` autofix scope (off by default) passes `Feature.init` for `{ Feature() }` inside parentheses |
| generic-declarations | format | `generic-declarations`: a list of plain names past the measure (names + longest name > 8) or the line limit gets a line per name; a composition constraint, or a `where` clause next to list constraints, moves every list constraint to the `where` clause, one per line, with `{` on its own line. `function-declarations` puts a generic function's single parameter on its own line unless the whole function is one line |
| golden-path | not supported | restructuring control flow depends on what the code does; upstream `UseEarlyExits` is off |
| guard-groups | not supported | logical grouping |
| inlinable-public-api | format, opt-in | `inlinable-public-api`, off by default: warns on a public function, initializer, subscript or computed property without `@inlinable` (adding it can break the build); adds `@usableFromInline` on its own line to an internal member an `@inlinable` body names in the same body |
| modifier-order | format | `modifier-order`: access first, `override` before `static`/`class`/`final`, others in place |
| nested-call-hugging | format | `argument-layout` hugs the calls it breaks; `nested-call-hugging` hugs wrapped lone calls and reports three calls open on a line |
| responsibility-names | lint | `responsibility-names`: `…Manager`, `…Helper`, `…Handler`, `…Coordinator` with a domain in front |
| spi-internals | lint | `spi-internals`: `@_spi(Internals)` without `_`, `_` outside Internals, and a non-public mirror named like a new API (a public or underscored function's name plus a capitalized suffix, same parameters): it takes one more `_` |
| struct-initializers | format, partly | `struct-initializers`: writes out the memberwise initializer, defaults moved into it, when it can match the compiler's (no wrapper, `lazy` or pattern, every type written or a literal's); fixes `name = value` to `self.name = value` in an initializer. Warns on a property default in a struct with an initializer, an extension initializer that assigns instead of calling `self.init`, and the structs it can't write for. Wrapped (`@State`, `@Dependency`, …), `private` and `let`-with-value properties, `private` structs and macro-attributed structs are left out of the check |
| switch-true | lint | `switch-true`: every case tests one value; and an `if` chain of three or more conditions with a final `else` that chooses a value (every branch one expression, the chain a getter's, closure's or function's only statement, or an `if` expression's value) |
| ternary-switch | lint, partly | `ternary-nesting` reports nested ternaries; an `if` chain of three or more is a warning candidate |
| type-layout | format, partly | `type-layout`: moves members into order (operators, stored properties, initializers and class overrides, computed properties, methods with `hash(into:)` first), comments right above a member moving with it and section marks or comments set off by a blank line staying in place; an `#if` block among the members, a member before an enum's cases and a class that isn't `final`, `open` or subclassed in its file are warnings; `@Feature` types are left to `tca-feature-layout` |
| type-on-the-left | format | `type-on-the-left`: `T(…)`/`T.member` after `: T` becomes `.init(…)`/`.member`; without an annotation, `explicit-property-type` reports |
| weak-captures | format, partly | `weak-captures`: `self?.` in two or more statements; unwraps once with `guard let self else { return }` when every statement starts with `self?.` and no nested closure uses `self`; whether a closure should capture weakly needs types |
| trailing-closures | format, partly | `trailing-closures`: moves an unlabeled last closure out of the parentheses; a labeled one only with `move-labeled-closures:true`, else a warning; the mixed form and conditions are warnings |

37 format (8 partly), 11 lint (2 partly, 1 with an opt-in fix), 0 not started, 2 not supported. trailing-closures is a page added after the first 49.

The project-specific Composable Architecture rules from the arx-browser StyleChecker are ported as
opt-in rules: `reduce-switch`, `reducer-name-suffix`, `reducer-action-equatable`, `legacy-view-store`,
`legacy-reduce-into` (lint), and `tca-feature-layout`, which moves a feature's members into order.
Turn them on in a project's `.swift-format` file.

## Upstream rules

Recorded in code in `Sources/SwiftFormat/API/Configuration+CaptureContext.swift`.

| Upstream rule | Fork | Reason |
| --- | --- | --- |
| AlwaysUseLowerCamelCase | on | naming, as `prefer-lower-camel-case` (the old names still work); warns only, since a rename can break the build |
| TypeNamesShouldBeCapitalized | on | naming; warns only |
| UseShorthandTypeNames | on | type-sugar; patched for extension-generic-constraints |
| UseSingleLinePropertyGetter | on | read-only-properties |
| NoBlockComments | on | comments |
| UseTripleSlashForDocumentationComments | on | comments |
| OrderedImports | on | your choice: sorted imports, `@testable` ones grouped after the rest; 289 arx-browser files |
| UseLetInEveryBoundCaseVariable | off | contradicts pattern-let |
| NoEmptyLinesOpeningClosingBraces | off | contradicts if-chain-separation (blank line before `} else`) |
| NoEmptyTrailingClosureParentheses | off | contradicts the `CocoaView() { $0` configuration shape |
| UseSynthesizedInitializer | off | contradicts struct-initializers |
| NoLeadingUnderscores | off | contradicts spi-internals |
| ValidateDocumentationComments | off | contradicts documentation-parameters (asks for `- Parameter` with one parameter) |
| UseEarlyExits | off | matches golden-path, but its rewrite relies on the printer |
| AlwaysUseLiteralForEmptyCollectionInit | off | adds types to locals the guide lets infer |
| AmbiguousTrailingClosureOverload, AvoidRetroactiveConformances, DoNotUseSemicolons, DontRepeatTypeInStaticProperties, FileScopedDeclarationPrivacy, FullyIndirectEnum, GroupNumericLiterals, IdentifiersMustBeASCII, NoAccessLevelOnExtensionDeclaration, NoAssignmentInExpressions, NoCasesWithOnlyFallthrough, NoLabelsInCasePatterns, NoParensAroundConditions, NoPlaygroundLiterals, NoVoidReturnOnFunctionSignature, OneCasePerLine, OneVariableDeclarationPerLine, OnlyOneTrailingClosureArgument, ReplaceForEachWithForLoop, ReturnVoidInsteadOfEmptyTuple, UseExplicitNilCheckInConditions | off | not in the guide (on upstream) |
| AllPublicDeclarationsHaveDocumentation, BeginDocumentationCommentWithOneLineSummary, NeverForceUnwrap, NeverUseForceTry, NeverUseImplicitlyUnwrappedOptionals, OmitExplicitReturns, SwiftTestingNamingConventions, UseWhereClausesInForLoops | off | not in the guide (off upstream too) |

## Where the fork departs from the StyleChecker

- `attributed-declaration-spacing`: in a code block, only declaration neighbours count. The
  StyleChecker also reported a statement right after an attributed local, which its own message ("A
  declaration after an attributed one…") and the guide ("adjacent declarations") don't ask for.
- `ternary-nesting` and `trailing-operator` read folded trees (swift-format folds operators before
  rules run). They report at the same tokens; the ported tests pass unchanged.
- The StyleChecker's GitHub annotation output is not ported; swift-format prints
  `path:line:column: warning: [id] message`.

## Limits of the printer bypass

- There is no indentation model. Rules that move a line move its continuation lines by replacing an
  indentation prefix, which assumes the author indented consistently. A real indentation pass
  (expected indentation from syntax nesting) is the next piece of infrastructure, and rules such as
  switch-case-layout or closure-types need it.
- Layout must keep swift-declarative-configuration closures as written: `Example { $0` on the
  call's line and the chain one level in. The pretty-printer breaks after `{` and indents the chain
  again; with the printer bypassed nothing touches them, and `CaptureContextPipelineTests` checks
  that. An indentation pass has to treat `{ $0` as opening one level, not two.
- Multiline string literals carry their indentation in the literal's text, not trivia. Rules report
  a shape that holds one but don't move it.
- Format rules run in the order `rulePriorities` gives: higher priority first, rules without an
  entry at 0, equal priorities by rule name. Where two rules interact, a rule still has to produce
  what the other would (`trailing-operator` puts a ternary's `?` where `ternary-indentation`
  would), so the result doesn't depend on order; priorities are for cases where it can't.

  ```json
  { "rulePriorities": { "trailing-operator": 10, "ternary-indentation": 5 } }
  ```
- The printer's whitespace findings are replaced only where the guide asks for them:
  `trailing-whitespace` and `final-newline` (the `.editorconfig`'s `trim_trailing_whitespace` and
  `insert_final_newline`). The printer also collapsed runs of blank lines (`maximumBlankLines`);
  arx-browser has 20 such runs, and the guide doesn't say whether to collapse them.
- Upstream's `NoCasesWithOnlyFallthrough.swift` declares a module-wide `TriviaPiece.isNewline`
  that shadows swift-syntax's and only counts `\n`. Fork code uses its own `isLineBreak`; upstream
  code that calls `isNewline` still misses `\r\n`.
- Upstream's `assertFormatting` re-runs the printer as a sanity check. That check rejects correct
  printer-free output in two cases (an operator before a comment, and custom operators that stay
  unfolded), so those tests go through `SwiftFormatter` directly.

## Guard layout

The formatter rewrites a guard only when
its shape is wrong; where more than one shape is acceptable it keeps the one the author wrote.
Which of two valid shapes reads better depends on the code around the guard (neighbouring guards
of the same kind, their lengths, logical groups), which syntax can't tell, so it isn't inferred.

Two measurements, both existing; `GuardShape` holds them:

- **Fits (L)**: the guard as one line, `guard … else { … }` counted from `guard` without
  indentation, is within the preferred line limit (80 by default).
- **Short (S)**: the single `else` statement is at most the condition's length plus 16. The
  condition is the conditions as written on the `guard` line, or the longest condition line
  when they are below `guard`.

| # | Written as | L | S | Result | Rewritten | Warned | Rule |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | one line, one statement | yes | any | kept | no | no | — |
| 2 | one line, one statement | no | yes | two lines: `else { … }` below | yes | yes | guard-two-line |
| 3 | one line, one statement | no | no | block | yes | yes | guard-complex-else-block |
| 4 | one line, several statements or a trailing comment | any | — | block, comment inside | yes | yes | guard-complex-else-block |
| 5 | block, one statement | yes | yes | **author's choice**: kept | no | no | — |
| 6 | block, one statement | no | yes | two lines: `else { … }` below | yes | yes | guard-trivial-else-block |
| 7 | block, a long statement, several, or a comment | any | — | kept | no | no | — |
| 8 | two lines, `guard …` / `else { … }` | any | yes | kept | no | no | — |
| 9 | two lines | any | no | block, `else {` up to the condition | yes | yes | guard-complex-else-block |
| 10 | `else {` alone under the condition | any | yes | two lines | yes | yes | guard-split-else-block |
| 11 | `else {` alone under the condition | any | no | `condition else {` block | yes | yes | guard-split-else-block |
| 12 | conditions below `guard`, block with one statement | — | yes | `else { … }` | yes | yes | guard-trivial-else-block |
| 13 | first condition on the `guard` line, others below | — | — | every condition below `guard` | yes | yes | guard-condition-on-keyword-line |
| 14 | three or more conditions on the `guard` line | any | any | every condition below `guard`, `else` closing the list; an exit more than 16 longer than the longest condition gets a block | yes | yes | guard-condition-on-keyword-line |
| 15 | two conditions on the `guard` line | yes | — | kept (two short conditions may stay) | no | no | — |

```swift
// 1 and 5: both kept, the guard fits
guard first > 0 else { return 0 }

guard first > 0 else {
	return 0
}

guard let value else { throw ProcessError.nilValue }

// 2: past the line, a short exit goes below
guard let a = candidates.first(where: condition) else { throw LocalError.noMatchingCandidatesFound }
// →
guard let a = candidates.first(where: condition)
else { throw LocalError.noMatchingCandidatesFound }

// 6: a block whose one-line form would be past the line
guard let first = candidates.first(where: { $0.isEligibleForTheCurrentSelection }) else {
	return nil
}
// →
guard let first = candidates.first(where: { $0.isEligibleForTheCurrentSelection })
else { return nil }

// 14: three conditions that share an exit
guard isSidebarEnabled, isToolbarVisible, !isContentLoading else { return }
// →
guard
	isSidebarEnabled,
	isToolbarVisible,
	!isContentLoading
else { return }

// 9: a short condition under a much longer exit
guard let self
else { throw LocalError.somethingUnexpectedHappened }
// →
guard let self else {
	throw LocalError.somethingUnexpectedHappened
}
```

Rows 1 and 5 cover any single short exit, not only the guide's `return`, `return nil`,
`return .none`, `break` and `continue`. Rows 6, 9, 12 and the split rows follow the guide's
pages as they stand; they are the ones to look at if the author's-choice principle should reach
further. No threshold beyond L and S is used; none is proposed.

The guard pages now say both forms are correct for a trivial exit and that tools leave either form
where the guard fits the line.

`guard-trivial-else-block` now names the statement it moves: "Put the short exit on the `else`
line, below the condition: `else { return nil }`. The guard is too long for one line."

In arx-browser the guard rules now report 1,355 guards (1,597 before this revision):
guard-two-line 718, guard-complex-else-block 560, guard-trivial-else-block 74,
guard-split-else-block 3. Formatting with every default changes 1,913 files; a second pass
changes none. `prefer-lower-camel-case` reports 44 names, `acronym-case` none. With the
listing of three or more conditions, 218 more guards change; formatting with every default then
changes 1,947 files and a second pass still changes none.

## Argument layout

Decided 2026-11-28, for calls (`argument-layout`) and function and initializer parameters
(`function-declarations`). Both only break lists; a list written one element per line stays so.

- **Calls and macros** (`#expect(…)`): three or more arguments with a label go one per line.
  Two labeled arguments on one line are never moved for their labels, only a warning: the author
  judges their weight and breaks them by hand, or silences the warning with
  `// format:disable:next argument-layout` (or `// swift-format-ignore: argument-layout`) above
  the statement. The `inline-labeled-arguments` parameter (1 by default) is how many labeled
  arguments a call keeps on one line without the warning; 2 turns it off, for a project in
  `ruleParameters` or for a file or region with `// format:adjust argument-layout
  inline-labeled-arguments:2`. Past the line limit the call still breaks. Otherwise the call, measured from its name (`decode` in
  `JSONDecoder().decode(…)`, a macro's `#`) through `)`, has to fit the preferred line limit,
  scaled for the argument count: all of it for one argument, half of it for ten or more. A
  trailing closure, and a closure written as the last argument, is neither counted nor measured.
  An argument that spans lines with more arguments after it breaks the list, as does a breaking
  call among other arguments. Length breaks go from the outermost call in, so an inner call is
  measured on the line it moves to. Calls in string interpolations are left alone.
- **Parameters**: two or more go one per line, even when the signature fits. One parameter stays
  when the signature through its return type fits the limit. The exception, from the guide page:
  at most three parameters whose internal names have one to three characters (the label doesn't
  count: `byID id` is `id`), when the signature fits the plain preferred line length, not the
  limit scaled for the count (`(_ a: Int, _ b: Int)` and `(lhs: Self, rhs: Self)` stay, `(title: String, count: Int)`
  breaks); it is the `hasShortParameterNames` predicate in `FunctionDeclarations.swift`.
- **Generic parameters** (`generic-declarations`): a list of plain names stays as written while
  the number of names plus the longest name's length is at most 8 (`<A, B, C>` 4, `<Arg1, Arg2>`
  6) and its line fits; past that, one name per line and `>` on its own line. A list with a
  constraint is left alone.
- **Attributes**: `@available(…)` and other attribute arguments aren't calls, so no layout rule
  touches them: `@available(macOS 15, *)` on one line, and `@available(⏎ *, deprecated,⏎
  message: …⏎)` with its first two arguments sharing a line, both stay.
- **Hugging**: when a call's only argument is a call that breaks, the outer call stays open on its
  line, `outer(inner(` … `))`. At most two calls open on a line; a third breaks.
  `nested-call-hugging` hugs a lone call written a level deeper (the innermost pair of a chain)
  and reports three calls open on one line.
- `argument-alignment` breaks the Objective-C shape (`f(a: 0,⏎ b: 1)`) for calls and parameters.

```swift
someFunctionCall(0, arg2: 0) {} // one of two arguments is unlabeled
let user: User = fetchUser(byID: id, includingArchived: true) // ⚠️ reported, left as written
sum(0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10) { result in print($0) } // 39 of 40

someFunctionCall(anotherCall(
	arg1: "first-argument",
	arg2: "second-argument"
))
```

Rule parameters are set in the configuration, or by `format:adjust` comments (see Format comments):

```json
{ "ruleParameters": { "argument-layout": { "inline-labeled-arguments": 2 } } }
```

### Autofix

Every rule that fixes something reads an `autofix` parameter (`Rules/CaptureContext/Autofix.swift`):
`true`/`all`, `false`/`none`, a comma-separated list of the rule's scopes, or scopes taken away with
`-` (`-class` alone starts from all). A fix that is off still reports.

```json
{ "ruleParameters": { "type-layout": { "autofix": "struct,enum" } } }
```

```swift
// format:adjust type-layout autofix:false
```

| Rule | Scopes | Default |
| --- | --- | --- |
| `type-layout` | `struct`, `enum`, `class`, `actor`, `extension` | all |
| `tca-feature-layout`, `comment-spacing`, `documentation-parameters`, `if-chain-separation`, `weak-captures`, `trailing-closures` | none | on |
| `explicit-property-type` | `locals`, `properties` | all |
| `struct-initializers` | `memberwise`, `self` | all |
| `explicit-self` | `qualify`, `drop` | all |
| `function-references` | `nullary` | none |

Member moves (`type-layout`, `tca-feature-layout`) go through `MemberOrder`: comments right above a
member move with it, a section mark or a comment set off by a blank line stays in place, and a type
with an `#if` block among its members is only reported.

The line limit is configurable:

```json
{ "preferredLineLimit": { "local": 80, "global": 120 } }
```

`local` counts from the line's first character, `global` (off by default) counts indentation at the
tab width; a shape fits when it is within both. Guards use the same limit.

In arx-browser the rules would break 33,436 calls and 1,115 signatures, in about 2,000 files;
about 25,400 calls by their labels, the rest by length or because a call inside them breaks.
The 15,141 calls with two labeled arguments among them are now reported instead of broken. `nested-call-hugging` warns on 233 calls.

## Trailing closures

`trailing-closures` (trailing-closures.md) moves the closures at the end of a call's arguments out
of the parentheses: the first without its label, each later one with its own on the line that
closes the one before. Empty parentheses go.

```swift
withAnimation(duration: .seconds(1), body: {
	text = "\(count + 1)"
}, completion: {
	print("animation finished")
})
→
withAnimation(duration: .seconds(1)) {
	text = "\(count + 1)"
} completion: {
	print("animation finished")
}
```

Closures stay inside the parentheses in the condition of `if`, `guard`, `while` and `repeat`, a
`for … in` sequence and a `switch` subject (outside any parentheses, brackets or closure there);
when a non-closure argument follows them; and in a call written one argument per line, for a
one-line closure with a label (`uniquingKeysWith: { first, _ in first }`). A function reference
isn't a closure.

Moving the first closure drops its label. Swift then binds the trailing closure by a forward scan,
which can pick an earlier defaulted closure parameter than the label named (`f(onStart: (() ->
Void)? = nil, onEnd: (() -> Void)? = nil)`: `f(onEnd: {})` and `f {}` differ), and syntax can't see
the declaration. So:

| Case | What happens |
| --- | --- |
| First closure without a label (`tabs.map({ $0.title })`, `f(x, { … })`) | format: moved, no label lost |
| First closure with a label (`run(after: 2, perform: { … })`) | warning; moved with `move-labeled-closures:true` |
| Only the last of several closures trailing (`body: { … }) { … }`) | warning: the trailing one's label isn't written anywhere |
| A later closure without a label (`f({ … }, { … })`) | warning, same reason |
| A trailing closure in a condition (`if items.contains { $0.isPinned } {`) | warning: the label to restore isn't known |
| A multiline closure that would change indentation (one argument per line), a comment between closures | warning |

The parameter is set per project or per region:

```json
{ "ruleParameters": { "trailing-closures": { "move-labeled-closures": true } } }
```

```swift
// format:adjust trailing-closures move-labeled-closures:true
```

The rule runs before the layout rules (a built-in priority, which `rulePriorities` overrides), so
argument-layout lays out the call it leaves. argument-layout neither counts nor measures the
closures at the end of a call, so it no longer breaks `body: { … }, completion: { … }` into
labeled arguments.

## Operator chains

`operator-layout`: when an operand of a chain of binary operators spans lines, every operator of
the chain starts a line, at the indentation of the line the chain starts on. Parentheses end a
chain. With `argument-layout`, the guide's `#expect` shape comes out as:

```swift
#expect(
	(try? JSONDecoder().decode(
		Client.Capabilities.self,
		from: JSONEncoder().encode(parameters["capabilities"])
	))
	!= nil
)
```

It moves 457 operators in arx-browser.

## Closure layout

`closure-layout`: a line past the preferred line limit because of a single-line closure breaks
inside the closure, after `{`, or after `in` when it has a signature. Its statements go one per
line, one level in, and `}` closes at the line's indentation. The outermost closure breaks first,
the leftmost of siblings, and the lines that leaves are measured again. A closure whose braces are
on one line around a body that spans lines (`{ a(); b(⏎…⏎)) }`) breaks the same way.

```swift
unpinnedTabs: Array(ids[4...]).enumerated().filter {
	!$0.offset.isMultiple(of: 2)
}.map(\.element)
```

A `{ $0` whose chain already starts on the next line is the author's declarative-configuration
shape: it isn't on one line, so it stays. Closures are also left alone in an argument other than
the last of a one-line argument list (that list is `argument-layout`'s), in `if`/`guard`/`while`
conditions, in one-line blocks of those statements, in string interpolations, and when they hold
a comment or a multiline string literal.

In arx-browser it breaks 4,053 closures after the other rules. With every fork default, formatting
arx-browser changes 1,913 files, and a second pass changes none.

## Switch layout

Decided 2026-11-28. A switch is consistent: every body on its case line, or every body on the next
line. What the switch already shows decides which, so nothing is measured:

- a blank line between cases: expanded, every body on the next line and a blank line before every
  case (`switch-case-layout` and `switch-case-separation`);
- otherwise any body on its own line (or several statements on one case line): medium, every body
  on the next line;
- otherwise compact, left as written;
- a simple mapping spread over lines (every body a lone value: `.normal`, `nil`, `0`,
  `Mode.dark`, `return .none`, on the line after its case) goes back on the case lines when each
  joined line fits the preferred line limit. Bodies that call something stay medium.

A switch the rule rewrites must not come out medium with a complex case, which the guide calls
wrong: when a case has three or more statements or one over several lines (a pick), the rewritten
switch is expanded, with a blank line before every later case. A switch already written medium is
left as the author wrote it. In arx-browser `switch-case-layout` moves 907 bodies
in 94 files; one multi-line case, such as a three-line ternary, moves its one-line siblings too.
`// format:disable:next switch-case-layout` above a switch keeps its layout.

## Format comments

Besides swift-format's `// swift-format-ignore[: Rule]` and `// swift-format-ignore-file`, `format:`
comments change which rules are active. Each file starts with the rules the configuration turns on
and an empty stash; nothing carries over to other files, so a forgotten `enable` or `restore` stays
in its file.

| Comment | Effect |
| --- | --- |
| `// format:disable <rules>` | removes the rules from the active set |
| `// format:enable <rules>` | adds them, even rules the configuration leaves off |
| `// format:stash <rules>` | moves the active ones among them to the stash, as one entry |
| `// format:restore <rules>` | brings back the stashed ones among them, and undoes their adjustments; others are left alone |
| `// format:restore last` | undoes the last `stash` or `adjust` |
| `// format:adjust <rule> <key>:<value>` | sets a rule parameter from here on, as one stash entry; `<key>:default` goes back to the configured value |
| `// format:disable:next <rules>`, `:this`, `:previous` | off for one statement |
| `// format:enable:next <rules>`, `:this`, `:previous` | on for one statement |
| `// format:stash:next`, `// format:restore:next`, `// format:adjust:next …` | the same, for one statement: the active rules off, the stashed ones on, the parameter set |
| `// format:disable:next:3 <rules>`, `:previous:3` | any scoped command, for the statements on the next or previous three lines |

`<rules>` are names separated by spaces or commas, or the keywords `all` (every rule),
`configured` (the rules the configuration turns on) and `active` (the rules on at that point).
Without rules, `disable` and `enable` mean `all`, `stash` means `active`, and `restore` means
`last`. `disable` and `enable` are stateless; only the stash remembers. `enable` doesn't touch
parameters: an adjustment holds until a `restore` undoes it or the file ends.

`adjust` takes a rule name and its `key:value` pairs, and can name more rules after them:
`// format:adjust argument-layout inline-labeled-arguments:2`. A scoped `adjust` changes nothing
after its lines. A count counts lines, blank ones included, and each covers the statement that
starts on it.

```swift
// format:adjust argument-layout inline-labeled-arguments:2
let title: Text = Text(name).font(.system(size: 12, weight: .bold))
let shadow: NSColor = NSColor(white: 0, alpha: 0.5)
// format:restore last

// format:disable:next:2 argument-layout
let header: Font = .system(size: 17, weight: .semibold)
let footer: Font = .system(size: 11, weight: .regular)
```

```swift
// format:stash trailing-operator ternary-indentation
let value = condition ?
	first :
	second
// format:restore last

// format:disable:next switch-case-layout switch-case-separation
switch outcome {
case let .json(text):
	guard let event else { return .closed }

	return .event(event)

case .other: return .closed
case .busy: return .busy
}
```

A line-scoped comment covers the whole statement or declaration that starts on its line, so
`disable:next` above a `switch` or `guard` covers all of it. As with `swift-format-ignore`, a state
applies to a node only when one range covers the whole node. Lint and format both honour the
comments. Upstream rules that read the whole file at once (`OrderedImports`,
`FileScopedDeclarationPrivacy`, …) run on the whole file when a comment enables them anywhere in it.

## Open questions

These depend on judgement the guide leaves to the reader ("balance", "visual weight"). No rule
invents a threshold for them; each section says what the fork does now and what could settle it.
Examples marked ❌ and ✅ are the guide's own. Guards are settled; see Guard layout.

### 1. When a switch or `if` chain expands

Pages: switch-case-layout, switch-case-separation, if-chain-separation.

"When any case is complex enough to benefit from separation, separate every case." What is
complex? arx-browser, `ElementPickerSession.swift`:

```swift
switch try await page.evaluateElementPickerScript(source, maximumBytes: maximumBytes) {
case let .json(text):
	guard let event = try? JSONDecoder().decode(Event.self, from: Data(text.utf8))
	else { return .event(.init(state: "closed")) }

	return .event(event)

case .other: return .event(.init(state: "closed"))
case .busy: return .busy
case .timedOut: return .timedOut
}
```

`switch-case-separation` reads the author's blank line as the "expanded" decision and adds a blank
line before `.busy` and `.timedOut`. The result has one-line cases separated by blank lines, which
none of the guide's examples show: its expanded switch also puts each body on the next line.

Options:
- (a) Expanded means both: blank lines and bodies on their own line (switch-case-layout follows
  from separation).
- (b) A case is complex when its body has more than one statement, a comment or a nested block;
  the switch expands when any case is complex and compacts otherwise, ignoring existing blank
  lines.
- (c) Only harmonize toward what the author started (current), and leave layout to the author.

The same applies to `if` chains, which are lint-only today.

### 2. One line or one per line for the remaining lists

Calls and function parameters are settled; see Argument layout. Generic parameter lists, closure
types and read-only properties are not.

### 3. Camel case

Warnings only, never renames: a rename can break the build. Decided: `prefer-lower-camel-case`
warns on `is_iOS` and on a `__` prefix (`__send`); the author silences it (see Naming). Open:
`extension_`-style keyword escapes and acronym-first test names
(`URLInputAndSearchRemainDistinct`); it reported 44 names in arx-browser.

### 4. Upstream rules the guide doesn't mention

Lint counts in arx-browser with each turned on:

| Rule | Findings | What it asks |
| --- | --- | --- |
| AllPublicDeclarationsHaveDocumentation | 8200 | doc comment on every public declaration |
| BeginDocumentationCommentWithOneLineSummary | 3747 | a one-sentence summary first |
| OrderedImports | 858 | on since 03d5244. 803 of them put `@testable` imports after regular ones. The guide no longer shows interleaved imports: its only `@testable import` (attribute-own-line) stands alone, so nothing conflicts. |
| NeverForceUnwrap | 151 | no `!` |
| OnlyOneTrailingClosureArgument | 144 | no closure argument together with a trailing closure |
| OmitExplicitReturns | 135 | drop `return` in single-expression bodies |
| DoNotUseSemicolons | 94 | mostly `{ Issue.record("…"); return true }` in tests |
| ReplaceForEachWithForLoop | 50 | `for in` instead of `.forEach` |
| UseEarlyExits | 11 | `guard` instead of `if … else { return }` (golden-path), rewrite needs the printer |
| others | 0–9 each | |

## Naming

The naming rules (`prefer-lower-camel-case`, `acronym-case`, `type-names-should-be-capitalized`)
warn and never rename: a rename can break the build. They report where a name is declared, never
where it is used: a call to, a member of, or an `override` of an API the author may not control
gets no warning, and neither does a shorthand unwrap (`if let user_name {`).

```swift
let user_name: String = ""   // ⚠️ prefer-lower-camel-case
func fetch_user() {}         // ⚠️ prefer-lower-camel-case
print(user_name)             // no warning
Vendor.make_session()        // no warning
override func loadUrl() {}   // no warning
```

`prefer-lower-camel-case` was `always-use-lower-camel-case` (upstream `AlwaysUseLowerCamelCase`);
both old names still work in configurations and comments.

### Brands

naming.md accepts two spellings for a lowercase brand after the first word:

| Name | Result |
| --- | --- |
| `isIOS`, `minimumIOSVersion`, `iosVersion` | no warning |
| `is_iOS`, `minimum_iOSVersion` | `prefer-lower-camel-case` warns; silence it for the file |
| `isIos`, `minimumIosVersion` | `acronym-case`: rename to `isIOS`, `minimumIOSVersion` |

A brand is accepted as written (`iOS`, `macOS`), with its first letter raised (`MacOS`, `ICloud`),
in capitals (`IOS`), or lowercase at the start of a camel-case name (`iosVersion`). Any other mix
is reported, with the first letter raised as the suggestion.

### Acronyms

`acronym-case` warns when a declared name writes an acronym partly lowercase: `userId` → `userID`,
`imageUrl` → `imageURL`, `JsonFeed` → `JSONFeed`. It reads names with swift-casification. It only
reports letters the library would raise inside an uppercase run; uppercase runs it would lower are
acronyms or words it doesn't know (`importCSV`, `NeedATab`), already in one case. It also accepts
plural acronyms (`userIDs`), leading `_`/`__`, a trailing `_` and raw identifiers, and leaves a
wrong first letter to `prefer-lower-camel-case`. A raise that would split a word (`HTTPSites` read
as `HTTPS` + `ites`) is dropped. arx-browser had no findings.

### Configuring the lists

```json
{
  "naming": {
    "acronyms": ["HTML", "HTTP", "HTTPS", "ID", "IDFA", "JSON", "NPM", "NS", "SF", "SK", "SPM", "UI",
                 "ULID", "URI", "URL", "USID", "UUID", "UX", "XML", "YAML", "CSV"],
    "brands": ["iOS", "iPadOS", "macOS", "tvOS", "watchOS", "visionOS", "iCloud"]
  }
}
```

Each list replaces the default (shown by `swift-format dump-configuration`), so a project can add
or remove entries. Acronyms are written in capitals; `URL` also matches `url` and `Url`. The
default acronyms are swift-casification 0.7.0's without `VOID`, plus `HTTP`, `HTTPS` and `HTML`.
A mixed-case entry in `acronyms` (`iCloud`, `ICloud`) is read as a brand, since swift-casification
would write an acronym `ICLOUD`. The lists are read on every run; nothing is set globally.

| Name | Default lists | With `CSV` and `iCloud` added |
| --- | --- | --- |
| `exportCsvFile` | no warning | `exportCSVFile` |
| `syncsWithIcloud` | no warning | `syncsWithICloud` |
| `syncsWithICloud` | no warning | no warning |

### Silencing

```swift
// format:disable:next prefer-lower-camel-case
private func __send() {}

// swift-format-ignore: prefer-lower-camel-case
private func __receive() {}
```

For the whole file, at its top: `// swift-format-ignore-file: prefer-lower-camel-case`, or
`// format:disable prefer-lower-camel-case` from that line on.

swift-casification isn't in the CMake build, so a CMake build of the fork needs it added there too.

## swift-casification for camel case

Checked against the local checkout of `capturecontext/swift-casification`, with
`.case(.camel)` as the expected spelling of a name:

| Name | Defaults | With HTTP/HTML/iOS acronyms and `numbers.separator = ""`, `nextTokenMode = .override(.pascal)` | Guide |
| --- | --- | --- | --- |
| `isUrlValid` | `isURLValid` | `isURLValid` | `isURLValid` |
| `userId` | `userID` | `userID` | `userID` |
| `URLString` | `urlString` | `urlString` | `urlString` |
| `Bad_Name` | `badName` | `badName` | `badName` |
| `makeHTTPRequest` | `makeHttprequest` | `makeHTTPRequest` | `makeHTTPRequest` |
| `html5Parser` | `html_5_parser` | `html5Parser` | `html5Parser` |
| `ipv6Host` | `ipv_6_host` | `ipv6Host` | `ipv6Host` |
| `userIDs` | `userIDS` | `userIDS` | `userIDs` |
| `openURLs` | `openURLS` | `openURLS` | `openURLs` |
| `_iOS` | `_iOs` | `_ios` | `_iOS` |
| `macOS15Only` | — | `macOs15Only` | `macOS15Only` |
| `extension_` | `extension` | `extension` | allowed? |

With configuration it matches on acronyms and numbers. It differs on plural acronyms (`IDs`,
`URLs`) and mixed-case brands (`iOS`, `macOS`), and drops a trailing `_`. A naming rule on top of
it would compare a name with its `.camel` form after setting the leading `_`/`__` aside; the plural
and brand cases would need to be handled in the library, or allowed by the rule. It would add
swift-casification and its dependencies (swift-concurrency-extras, xctest-dynamic-overlay,
swift-keypaths-extensions, swift-keypath-mapping) to the formatter's package.

## Guide examples through `format`

Every `::prefer` and `::avoid` example of every guide page, run through `format` with the
defaults (2026-11-28, at commit `586aba9`; the full listing is in the session notes,
`guide-examples-through-format-586aba9.md`): 423 examples, 220 prefer, 199 avoid.
Placeholders (`{ ... }`, `...`, `// body`) are replaced with code that parses.

- **Prefer, 39 changed.**
  - 31 only gain `internal` on a file-scope declaration (`let spacing: CGFloat = isCompact ? 4 : 8`).
    The guide's examples elide access control; in production code the result is what
    explicit-access-control asks for.
  - 8 are laid out by rules kept on purpose, and each output is a shape the guide shows
    as correct:
    - function-declarations (6), for example `internal init(title: String, count: Int)` with one
      parameter per line;
    - argument-layout (1), `request.matches(state.main, state.windows, closing: tabID)` with one
      argument per line;
    - closure-layout (1), a 93-character `map { … }` broken after `{`.

    They depart from the goal of leaving intended code alone, not from the requirement.
- **Avoid, 128 changed, 71 unchanged.** No changed example comes out in a shape `format` produced
  and the guide calls wrong. Some keep the page's own problem, which a warning reports or which
  isn't supported: golden-path, dense-span, naming, explicit-self, ternary-switch, type-layout's
  member order. The one violation found, "a complex case in a compact switch" coming out medium,
  is fixed (see Switch layout).
