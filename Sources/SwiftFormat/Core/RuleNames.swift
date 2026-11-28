//===----------------------------------------------------------------------===//
//
// CaptureContext fork of swift-format: every rule is configured and reported by a kebab-case
// name. Upstream's type names (`UseShorthandTypeNames`) stay accepted as aliases in configuration
// files, configuration dictionaries and ignore comments.
//
//===----------------------------------------------------------------------===//

@_spi(Rules)
public enum RuleNames {
  /// `UseShorthandTypeNames` → `use-shorthand-type-names`, `IdentifiersMustBeASCII` →
  /// `identifiers-must-be-ascii`.
  public static func kebab(_ name: String) -> String {
    let characters = Array(name)
    var words: [String] = []
    var current = ""

    for (index, character) in characters.enumerated() {
      if character.isUppercase, !current.isEmpty, index > 0 {
        let previous = characters[index - 1]
        let next: Character? = index + 1 < characters.count ? characters[index + 1] : nil
        let endsAcronym = previous.isUppercase && (next?.isLowercase ?? false)
        if previous.isLowercase || previous.isNumber || endsAcronym {
          words.append(current)
          current = ""
        }
      }
      current.append(character)
    }

    words.append(current)
    return words.map { $0.lowercased() }.joined(separator: "-")
  }

  /// The configured name for a rule name or an upstream alias.
  public static func canonical(_ name: String) -> String {
    RuleRegistry.aliases[name] ?? renamed[name] ?? name
  }

  /// Fork rule names that changed, old to new, still accepted in configurations and comments.
  public static let renamed: [String: String] = [
    "always-use-lower-camel-case": "prefer-lower-camel-case"
  ]
}
