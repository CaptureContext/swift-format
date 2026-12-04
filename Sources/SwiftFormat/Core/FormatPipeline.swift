//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift.org open source project
//
// Copyright (c) 2014 - 2019 Apple Inc. and the Swift project authors
// Licensed under Apache License v2.0 with Runtime Library Exception
//
// See https://swift.org/LICENSE.txt for license information
// See https://swift.org/CONTRIBUTORS.txt for the list of Swift project authors
//
//===----------------------------------------------------------------------===//

/// A type that invokes individual format rules.
///
/// Note that this type is not a `SyntaxVisitor` or `SyntaxRewriter`. That is because, at this time,
/// we need to run each of the format rules individually over the entire syntax tree. We cannot
/// interleave them at the individual nodes like we do for lint rules, because some rules may want
/// to access the previous or next tokens. Doing so requires walking up to the parent node, but as
/// the tree is rewritten by one formatting rule, it will not be reattached to the tree until the
/// entire `visit` method has returned.
///
/// This file will be extended with a `visit` method in Pipelines+Generated.swift.
struct FormatPipeline {

  /// The formatter context.
  let context: Context

  /// Creates a new format pipeline.
  init(context: Context) {
    self.context = context
  }
}

// CaptureContext fork: format rules run in an order the configuration can change.

import SwiftSyntax

/// A format rule in the generated pipeline.
struct FormatRuleEntry {
  /// The name the rule is configured by.
  let name: String

  /// Runs the rule over a tree.
  let rewrite: (Context, Syntax) -> Syntax
}

extension FormatPipeline {
  /// CaptureContext fork: priorities rules have when the configuration gives them none.
  /// The rules that add code or move it run first (20), so the layout rules measure the lines they
  /// leave: a `self.` or a type annotation can push a call past the line limit.
  /// `trailing-closures` runs next, so the layout rules lay out the call it leaves;
  /// `closure-types` runs after the signature and call layout, so it measures the lines they leave.
  static let builtInPriorities: [String: Int] = [
    "explicit-self": 20,
    "explicit-property-type": 20,
    "struct-initializers": 20,
    "function-references": 20,
    "weak-captures": 20,
    "type-layout": 20,
    "tca-feature-layout": 20,
    "documentation-parameters": 20,
    "trailing-closures": 10,
    "closure-types": -10,
  ]

  /// The rules in the order they run: higher `rulePriorities` value first (or the built-in one),
  /// rules without one at 0, and rules with the same priority by name.
  static func ordered(
    _ rules: [FormatRuleEntry],
    priorities: [String: Int]
  ) -> [FormatRuleEntry] {
    rules.sorted { lhs, rhs in
      let lhsPriority = priorities[lhs.name] ?? builtInPriorities[lhs.name] ?? 0
      let rhsPriority = priorities[rhs.name] ?? builtInPriorities[rhs.name] ?? 0
      if lhsPriority != rhsPriority { return lhsPriority > rhsPriority }
      return lhs.name < rhs.name
    }
  }
}
