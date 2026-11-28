//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift.org open source project
//
// Copyright (c) 2014 - 2023 Apple Inc. and the Swift project authors
// Licensed under Apache License v2.0 with Runtime Library Exception
//
// See https://swift.org/LICENSE.txt for license information
// See https://swift.org/CONTRIBUTORS.txt for the list of Swift project authors
//
//===----------------------------------------------------------------------===//

extension Configuration {
  /// Creates a new `Configuration` with default values.
  ///
  /// This initializer is isolated to its own file to make it easier for users who are forking or
  /// building swift-format themselves to hardcode a different default configuration. To do this,
  /// simply replace this file with your own default initializer that sets the values to whatever
  /// you want.
  ///
  /// When swift-format reads a configuration file from disk, any values that are not specified in
  /// the JSON will be populated from this default configuration.
  public init() {
    // CaptureContext fork: upstream's registry defaults with the guide's keep/drop decisions applied.
    // See `Configuration+CaptureContext.swift`.
    self.rules = Self.captureContextRuleEnablements
    self.maximumBlankLines = 1
    self.lineLength = 100
    // CaptureContext fork: tabs shown two columns wide, as the guide's `.editorconfig` says.
    self.tabWidth = 2
    self.indentation = .tabs(1)
    self.spacesBeforeEndOfLineComments = 2
    self.respectsExistingLineBreaks = true
    self.lineBreakBeforeControlFlowKeywords = false
    self.lineBreakBeforeEachArgument = false
    self.lineBreakBeforeEachGenericRequirement = false
    self.lineBreakBetweenDeclarationAttributes = false
    self.prioritizeKeepingFunctionOutputTogether = false
    self.indentConditionalCompilationBlocks = true
    self.lineBreakAroundMultilineExpressionChainComponents = false
    self.fileScopedDeclarationPrivacy = FileScopedDeclarationPrivacyConfiguration()
    self.indentSwitchCaseLabels = false
    self.spacesAroundRangeFormationOperators = false
    self.noAssignmentInExpressions = NoAssignmentInExpressionsConfiguration()
    self.multilineTrailingCommaBehavior = .keptAsWritten
    self.multiElementCollectionTrailingCommas = true
    self.reflowMultilineStringLiterals = .never
    self.reflowComments = ReflowCommentsConfiguration()
    self.indentBlankLines = false
    // CaptureContext fork: format rules own layout; the pretty-printer is bypassed.
    self.usePrettyPrinter = false
    // CaptureContext fork: format rules run by priority, then by name.
    self.rulePriorities = [:]
    self.preferredLineLimit = PreferredLineLimit()
    self.naming = NamingConfiguration()
    self.ruleParameters = RuleParameters()
    self.orderedImports = OrderedImportsConfiguration()
    self.swiftTestingNamingConventions = SwiftTestingNamingConventionsConfiguration()
  }
}
