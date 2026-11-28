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
| tab-indentation | lint | `tab-indentation`; trailing whitespace and the final newline are not checked yet |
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

12 format (3 partly), 13 lint (3 partly), 24 not started.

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
| UseEarlyExits | off | matches golden-path, but its rewrite relies on the printer |
| AlwaysUseLiteralForEmptyCollectionInit | off | adds types to locals the guide lets infer |
| AmbiguousTrailingClosureOverload, AvoidRetroactiveConformances, DoNotUseSemicolons, DontRepeatTypeInStaticProperties, FileScopedDeclarationPrivacy, FullyIndirectEnum, GroupNumericLiterals, IdentifiersMustBeASCII, NoAccessLevelOnExtensionDeclaration, NoAssignmentInExpressions, NoCasesWithOnlyFallthrough, NoLabelsInCasePatterns, NoParensAroundConditions, NoPlaygroundLiterals, NoVoidReturnOnFunctionSignature, OneCasePerLine, OneVariableDeclarationPerLine, OnlyOneTrailingClosureArgument, OrderedImports, ReplaceForEachWithForLoop, ReturnVoidInsteadOfEmptyTuple, UseExplicitNilCheckInConditions | off | not in the guide (on upstream) |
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
- Format rules run in generated, alphabetical order. Where two rules interact, the later one has to
  produce the earlier one's result (`trailing-operator` puts a ternary's `?` where
  `ternary-indentation` would).
- Without the printer, lint mode no longer reports trailing whitespace or a missing final newline,
  which the guide's `.editorconfig` asks for.
- Upstream's `assertFormatting` re-runs the printer as a sanity check. That check rejects correct
  printer-free output in two cases (an operator before a comment, and custom operators that stay
  unfolded), so those tests go through `SwiftFormatter` directly.

## Open questions

These depend on judgement the guide leaves to the reader ("balance", "visual weight"), so no rule
invents a threshold for them:

1. When a guard takes one line, two lines (`guard-two-line`) or a block (`guard-complex-else-block`).
   `guard-trivial-else-block` joins a trivial block onto the `else` line and can leave a long line.
2. When a switch or `if` chain is complex enough to expand. `switch-case-separation` expands a
   switch only when the author already separated one case; it never compacts one.
3. One line or one per line for arguments, parameters, generics, closure types and nested calls
   (argument-alignment, function-declarations, generic-declarations, closure-types,
   nested-call-hugging), and for read-only properties.
4. Restructuring operator chains so a group comes last (trailing-operator's second example).
5. Whether `AlwaysUseLowerCamelCase` should accept `extension_`-style keyword escapes and
   acronym-first test names (`URLInputAndSearchRemainDistinct`); it reports both in arx-browser.
6. Which of the upstream rules the guide doesn't mention to turn on.
