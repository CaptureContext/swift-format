# CaptureContext fork

This fork of [swift-format](https://github.com/swiftlang/swift-format) enforces the CaptureContext
swift-style guide (`capturecontext-utils-frontend/content/style-guide/swift/`, one page per rule).
The guide decides layout by visual weight and keeps the author's blank-line grouping, which
swift-format's line-width printer can't express. So the fork keeps swift-format's frame (rule
protocols, generated pipeline, configuration, findings, ignore directives, CLI, test harness) and
bypasses the printer.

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

CaptureContext rules use the guide's kebab-case ids as their configuration names and in findings:
`warning: [ternary-indentation] …`. Upstream rules keep their type names.

## The guide's 49 rules

| Guide rule | Status | Rule |
| --- | --- | --- |
| attribute-own-line | format | `attribute-own-line` |
| attributed-declaration-spacing | format | `attributed-declaration-spacing` |
| guard-condition-on-keyword-line | format | `guard-condition-on-keyword-line` |
| guard-trivial-else-block | format | `guard-trivial-else-block` |
| pattern-let | format | `pattern-let` |
| swiftui-state-qualified | format | `swiftui-state-qualified` |
| switch-case-separation | format | `switch-case-separation` |
| ternary-indentation | format | `ternary-indentation` |
| trailing-operator | format | `trailing-operator` |
| type-sugar | format | `UseShorthandTypeNames` (upstream) |
| read-only-properties | format, partly | `UseSingleLinePropertyGetter` (upstream) omits `get`; one line or expanded is not decided |
| comments | format, partly | `UseTripleSlashForDocumentationComments` and `NoBlockComments` (upstream); "why, not what" is not checkable |
| argument-alignment | lint | `argument-alignment` |
| comment-spacing | lint | `comment-spacing` |
| dense-span | lint | `dense-span` |
| documentation-parameters | lint | `documentation-parameters` |
| explicit-property-type | lint | `explicit-property-type` |
| function-declarations | lint, partly | `argument-alignment` covers the Objective-C-style shape only |
| guard-split-else-block | lint | `guard-split-else-block` |
| if-chain-separation | lint | `if-chain-separation` |
| if-expression-assignment | lint | `if-expression-assignment` |
| if-multiline-conditions | lint | `if-multiline-conditions` |
| naming | lint, partly | `AlwaysUseLowerCamelCase`, `TypeNamesShouldBeCapitalized` (upstream) |
| tab-indentation | lint + format | `tab-indentation` (lint); `trailing-whitespace`, `final-newline` (format) |
| ternary-nesting | lint | `ternary-nesting` |
| closure-attribute-order | not started | |
| closure-types | not started | |
| error-reporting | not started | |
| explicit-access-control | not started | |
| explicit-self | not started | |
| extension-generic-constraints | not started | `UseShorthandTypeNames` is patched to leave extended types alone |
| function-references | not started | |
| generic-declarations | not started | |
| golden-path | not started | upstream `UseEarlyExits` is off: its rewrite builds guards for the printer to lay out |
| guard-complex-else-block | not started | |
| guard-groups | not started | |
| guard-two-line | not started | |
| inlinable-public-api | not started | |
| modifier-order | not started | |
| nested-call-hugging | not started | |
| responsibility-names | not started | |
| spi-internals | not started | |
| struct-initializers | not started | |
| switch-case-layout | not started | |
| switch-true | not started | |
| ternary-switch | not started | |
| type-layout | not started | |
| type-on-the-left | not started | |
| weak-captures | not started | |

12 format (3 partly), 13 lint (3 partly; tab-indentation's whitespace parts also format), 24 not started.

The project-specific Composable Architecture rules from the arx-browser StyleChecker are ported as
opt-in lint rules: `action-domains`, `reduce-switch`, `reducer-name-suffix`,
`reducer-action-equatable`, `legacy-view-store`, `legacy-reduce-into`. Turn them on in a project's
`.swift-format` file.

## Upstream rules

Recorded in code in `Sources/SwiftFormat/API/Configuration+CaptureContext.swift`.

| Upstream rule | Fork | Reason |
| --- | --- | --- |
| AlwaysUseLowerCamelCase | on | naming |
| TypeNamesShouldBeCapitalized | on | naming |
| UseShorthandTypeNames | on | type-sugar; patched for extension-generic-constraints |
| UseSingleLinePropertyGetter | on | read-only-properties |
| NoBlockComments | on | comments |
| UseTripleSlashForDocumentationComments | on | comments |
| UseLetInEveryBoundCaseVariable | off | contradicts pattern-let |
| NoEmptyLinesOpeningClosingBraces | off | contradicts if-chain-separation (blank line before `} else`) |
| NoEmptyTrailingClosureParentheses | off | contradicts the `CocoaView() { $0` configuration shape |
| UseSynthesizedInitializer | off | contradicts struct-initializers |
| NoLeadingUnderscores | off | contradicts spi-internals |
| ValidateDocumentationComments | off | contradicts documentation-parameters (asks for `- Parameter` with one parameter) |
| OrderedImports | off | conflicts with attribute-own-line's example, which interleaves `@testable import` with the other imports |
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

## Open questions

These depend on judgement the guide leaves to the reader ("balance", "visual weight"). No rule
invents a threshold for them; each section says what the fork does now and what could settle it.
Examples marked ❌ and ✅ are the guide's own.

### 1. Guard shape: one line, two lines or a block

Pages: guard-trivial-else-block, guard-two-line, guard-complex-else-block.

```swift
guard let self else { return } // ✅ short, trivial exit
guard let pattern = loadAHAPPattern(named: "ShieldTransient") else { return } // ❌ "too long"

guard let first = candidates.first(where: condition)
else { throw LocalError.noMatchingCandidatesFound } // ✅ medium: two lines

guard let self
else { throw LocalError.somthingUnexpectedHappened } // ❌ "else much longer than the condition"

guard let self else {
	throw LocalError.somthingUnexpectedHappened
} // ✅ the block balances the weight
```

The ❌ one-liner is 78 columns, so "too long" isn't a line limit of 80 or 100. The two-liner rule
is about the ratio between condition and `else`.

What the fork does: `guard-trivial-else-block` joins `else {\n\treturn .none\n}` onto the `else`
line whatever the length. In arx-browser that produced
`guard let pending = state.automation.pending[id] else { return .none }` at two tabs in (73
characters plus indentation).

Options:
- (a) A column limit for a one-line guard, counting indentation at the tab width; past it the
  trivial exit goes to `else { … }` on the next line instead.
- (b) A ratio: `else` body at least as long as the condition means two lines (the guide's
  `guard let self` / `else { throw … }` ❌ would then be a block).
- (c) Leave length to the author: the rule only joins, never splits (current).

### 2. When a switch or `if` chain expands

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

### 3. One line or one per line for lists

Pages: argument-alignment, function-declarations, generic-declarations, closure-types,
nested-call-hugging, read-only-properties.

```swift
print(sum(2, 2)) // ✅ compact
super.viewDidAppear(animated: animated) // ✅ one labeled argument
func sum(_ a: Int, _ b: Int) -> Int { a + b } // ✅ "trivial", inline
func sendRequest(
	_ request: URLRequest,
	using session: URLSession
) async throws -> (Data, Response) // ✅ "must declare each arg on a new line"
let cardView: CardView = .init(
	model: cardModel,
	style: cardStyle
) // ✅ labels carry weight
```

What the fork does: reports only the Objective-C-style shape (`f(a: 0,\n\tb: 1)`) and formats
nothing.

Options:
- (a) Fix the Objective-C shape by expanding it: the author already broke the line, so every
  argument gets its own line. No threshold needed, and it would fix all 45 arx-browser
  findings, since the rule reports only that shape.
- (b) A count: two or more labeled arguments or parameters go one per line, unless every argument
  is unlabeled (`sum(2, 2)`).
- (c) A column limit for the joined form.

For read-only properties, `UseSingleLinePropertyGetter` removes `get` only; whether
`var diameter: Double { radius * 2 }` stays on one line is the same question.

### 4. Leading operators around a multiline group

Page: trailing-operator.

```swift
// ❌
let value = condition1 && (
	condition2 ||
	condition3
) && condition5

// what the fork produces
let value = condition1 && (
	condition2
	|| condition3
) && condition5

// ✅ the guide's
let value = condition1
&& (
	condition2
	|| condition3
)
&& condition5
```

The fork moves trailing operators only. A deterministic next step: when any operand of a chain
spans lines, every operator of that chain starts a line at the chain's indentation. Moving the
group last (the guide's third example) changes evaluation order and stays manual.

### 5. Camel case

Page: naming. `AlwaysUseLowerCamelCase` reports 44 names in arx-browser:

```swift
let extension_ = … // a keyword escape: 8 findings
func URLInputAndSearchRemainDistinct() // test names starting with an acronym
let ChromiumSetPageMediaBridgeSymbol = … // constants named after C symbols
```

Questions: is a trailing `_` keyword escape allowed (the guide only mentions `_`/`__` prefixes)?
Should test function names follow camel case? Constants mirroring external symbols? See below for
swift-casification.

### 6. Upstream rules the guide doesn't mention

Lint counts in arx-browser with each turned on:

| Rule | Findings | What it asks |
| --- | --- | --- |
| AllPublicDeclarationsHaveDocumentation | 8200 | doc comment on every public declaration |
| BeginDocumentationCommentWithOneLineSummary | 3747 | a one-sentence summary first |
| OrderedImports | 858 | 803 of them: `@testable` imports after regular ones. The guide's own example interleaves them (`import Foundation`, `@testable import Arx`, `import XCTest`), so this conflicts. |
| NeverForceUnwrap | 151 | no `!` |
| OnlyOneTrailingClosureArgument | 144 | no closure argument together with a trailing closure |
| OmitExplicitReturns | 135 | drop `return` in single-expression bodies |
| DoNotUseSemicolons | 94 | mostly `{ Issue.record("…"); return true }` in tests |
| ReplaceForEachWithForLoop | 50 | `for in` instead of `.forEach` |
| UseEarlyExits | 11 | `guard` instead of `if … else { return }` (golden-path), rewrite needs the printer |
| others | 0–9 each | |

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
