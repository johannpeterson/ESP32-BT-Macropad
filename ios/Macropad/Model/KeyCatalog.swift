/// Keys the user can pick for a key combination, with display names.
struct KeyOption: Identifiable, Hashable, Sendable {
  let name: String
  let macName: String?
  let key: HIDKey
  var id: UInt8 { key.usage }

  init(_ name: String, _ usage: UInt8, mac: String? = nil) {
    self.name = name
    self.macName = mac
    self.key = HIDKey(usage: usage)
  }

  func name(on platform: Platform) -> String {
    platform == .mac ? (macName ?? name) : name
  }
}

enum KeyCatalog {
  static let modifiersOnly = KeyOption("None (modifiers only)", 0x00)

  static let letters: [KeyOption] = (0..<26).map { i in
    KeyOption(String(UnicodeScalar(UInt8(0x41 + i))), UInt8(0x04 + i))
  }

  static let digits: [KeyOption] =
    (1...9).map { KeyOption(String($0), UInt8(0x1E + $0 - 1)) } + [KeyOption("0", 0x27)]

  static let named: [KeyOption] = [
    KeyOption("Enter", 0x28, mac: "Return"),
    KeyOption("Esc", 0x29),
    KeyOption("Tab", 0x2B),
    KeyOption("Space", 0x2C),
    KeyOption("Backspace", 0x2A, mac: "Delete"),
    KeyOption("Delete", 0x4C, mac: "Fwd Delete"),
    KeyOption("Insert", 0x49),
    KeyOption("Home", 0x4A),
    KeyOption("End", 0x4D),
    KeyOption("Page Up", 0x4B),
    KeyOption("Page Down", 0x4E),
    KeyOption("←", 0x50),
    KeyOption("→", 0x4F),
    KeyOption("↑", 0x52),
    KeyOption("↓", 0x51),
    KeyOption("Print Screen", 0x46),
  ]

  static let function: [KeyOption] = (1...24).map { (n: Int) -> KeyOption in
    KeyOption("F\(n)", HIDKey.f(n)!.usage)
  }

  static let punctuation: [KeyOption] = [
    KeyOption("-", 0x2D), KeyOption("=", 0x2E), KeyOption("[", 0x2F), KeyOption("]", 0x30),
    KeyOption("\\", 0x31), KeyOption(";", 0x33), KeyOption("'", 0x34), KeyOption("`", 0x35),
    KeyOption(",", 0x36), KeyOption(".", 0x37), KeyOption("/", 0x38),
  ]

  static let sections: [(title: String, keys: [KeyOption])] = [
    ("Special", named),
    ("Letters", letters),
    ("Digits", digits),
    ("Function keys", function),
    ("Punctuation", punctuation),
  ]

  private static let byUsage: [UInt8: KeyOption] = Dictionary(
    (sections.flatMap(\.keys) + [modifiersOnly]).map { ($0.key.usage, $0) },
    uniquingKeysWith: { a, _ in a })

  static func name(for key: HIDKey, on platform: Platform) -> String {
    if key.usage == 0 { return "" }
    return byUsage[key.usage]?.name(on: platform) ?? String(format: "Key 0x%02X", key.usage)
  }
}
