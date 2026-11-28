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

import Foundation
import SwiftSyntax

/// A rule that lints a given file.
@_spi(Rules)
public class SyntaxLintRule: SyntaxVisitor, Rule {
  /// Whether this rule is opt-in, meaning it's disabled by default. Rules are opt-out unless they
  /// override this property.
  public class var isOptIn: Bool {
    return false
  }

  /// The name the rule is configured and reported by. CaptureContext fork: defaults to the type
  /// name in kebab case (`use-shorthand-type-names`); the type name stays accepted as an alias.
  ///
  /// Declared on the class, rather than only in the `Rule` extension, so that overrides are
  /// dynamically dispatched when the rule is used through `Rule.Type`.
  public class var ruleName: String {
    RuleNames.kebab(String("\(self)".split(separator: ".").last!))
  }

  /// The context in which the rule is executed.
  public let context: Context

  /// Creates a new rule in a given context.
  public required init(context: Context) {
    self.context = context
    super.init(viewMode: .sourceAccurate)
  }
}
