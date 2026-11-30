// HID keyboard building blocks shared by the encoder and (later) the editor.

/// Modifier keys, as the bit mask in the first byte of a HID keyboard report.
/// HID has no separate Mac keys: Cmd *is* the GUI (Win) key and Option *is* Alt.
struct Modifiers: OptionSet, Hashable, Codable, Sendable {
  let rawValue: UInt8

  static let ctrl = Modifiers(rawValue: 0x01)
  static let shift = Modifiers(rawValue: 0x02)
  static let alt = Modifiers(rawValue: 0x04)  // Option on macOS
  static let gui = Modifiers(rawValue: 0x08)  // Win on Windows, Cmd on macOS

  static let option = alt
  static let cmd = gui
  static let win = gui
}

/// A HID keyboard usage code (Usage Page 0x07).
struct HIDKey: Hashable, Codable, Sendable {
  let usage: UInt8

  static let none = HIDKey(usage: 0x00)  // modifier-only tap, e.g. just Win
  static let enter = HIDKey(usage: 0x28)
  static let escape = HIDKey(usage: 0x29)
  static let backspace = HIDKey(usage: 0x2A)
  static let tab = HIDKey(usage: 0x2B)
  static let space = HIDKey(usage: 0x2C)
  static let printScreen = HIDKey(usage: 0x46)
  static let insert = HIDKey(usage: 0x49)
  static let home = HIDKey(usage: 0x4A)
  static let pageUp = HIDKey(usage: 0x4B)
  static let delete = HIDKey(usage: 0x4C)  // forward delete
  static let end = HIDKey(usage: 0x4D)
  static let pageDown = HIDKey(usage: 0x4E)
  static let right = HIDKey(usage: 0x4F)
  static let left = HIDKey(usage: 0x50)
  static let down = HIDKey(usage: 0x51)
  static let up = HIDKey(usage: 0x52)

  /// F1-F24.
  static func f(_ n: Int) -> HIDKey? {
    switch n {
    case 1...12: HIDKey(usage: UInt8(0x3A + n - 1))
    case 13...24: HIDKey(usage: UInt8(0x68 + n - 13))
    default: nil
    }
  }

  /// The key for a letter (a-z, case-insensitive) or digit, for use in chords.
  static func character(_ c: Character) -> HIDKey? {
    guard let a = c.lowercased().unicodeScalars.first?.value,
          c.unicodeScalars.count == 1 else { return nil }
    switch a {
    case 0x61...0x7A: return HIDKey(usage: UInt8(0x04 + a - 0x61))  // a-z
    case 0x31...0x39: return HIDKey(usage: UInt8(0x1E + a - 0x31))  // 1-9
    case 0x30: return HIDKey(usage: 0x27)  // 0
    default: return nil
    }
  }
}

/// One step of a macro.
enum MacroStep: Hashable, Codable, Sendable {
  /// Printable ASCII typed as-is (US layout).
  case text(String)
  /// One key press with modifiers held, e.g. Ctrl+Shift+Esc.
  case chord(Modifiers, HIDKey)
}
