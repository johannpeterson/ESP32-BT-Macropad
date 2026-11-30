/// Which computer a screen's macros are meant for. It only affects labels and
/// presets: on the wire, Cmd and Win are the same key, as are Option and Alt.
enum Platform: String, Codable, CaseIterable, Identifiable, Sendable {
  case windows
  case mac

  var id: Self { self }
  var displayName: String { self == .mac ? "Mac" : "Windows" }

  /// Modifiers in the order each platform conventionally writes them.
  var modifierOrder: [Modifiers] {
    // Mac: ⌃⌥⇧⌘ (Apple's menu order). Windows: Win+Ctrl+Alt+Shift.
    self == .mac ? [.ctrl, .alt, .shift, .gui] : [.gui, .ctrl, .alt, .shift]
  }

  func modifierName(_ m: Modifiers) -> String {
    switch (self, m) {
    case (.mac, .ctrl): "Control"
    case (.mac, .alt): "Option"
    case (.mac, .gui): "Command"
    case (.windows, .ctrl): "Ctrl"
    case (.windows, .alt): "Alt"
    case (.windows, .gui): "Win"
    default: "Shift"
    }
  }

  func modifierSymbol(_ m: Modifiers) -> String {
    switch (self, m) {
    case (.mac, .ctrl): "⌃"
    case (.mac, .alt): "⌥"
    case (.mac, .shift): "⇧"
    case (.mac, .gui): "⌘"
    default: modifierName(m)
    }
  }

  /// "⌘⇧4" on Mac, "Ctrl+Shift+Esc" on Windows.
  func describeChord(_ mods: Modifiers, _ key: HIDKey) -> String {
    let parts = modifierOrder.filter { mods.contains($0) }.map(modifierSymbol)
    let keyName = KeyCatalog.name(for: key, on: self)
    switch self {
    case .mac: return parts.joined() + keyName
    case .windows: return (parts + (keyName.isEmpty ? [] : [keyName])).joined(separator: "+")
    }
  }

  func describe(_ step: MacroStep) -> String {
    switch step {
    case .text(let s): "“\(s)”"
    case .chord(let m, let k): describeChord(m, k)
    }
  }

  /// One-line summary for a button tile.
  func summarize(_ steps: [MacroStep]) -> String {
    steps.map(describe).joined(separator: " ")
  }

  var presets: [Preset] { self == .mac ? Preset.mac : Preset.windows }
}

struct Preset: Sendable {
  let name: String
  let steps: [MacroStep]

  private static func key(_ c: Character) -> HIDKey { HIDKey.character(c)! }
  private static func chord(_ m: Modifiers, _ k: HIDKey) -> [MacroStep] { [.chord(m, k)] }

  static let windows: [Preset] = [
    Preset(name: "Copy", steps: chord(.ctrl, key("c"))),
    Preset(name: "Paste", steps: chord(.ctrl, key("v"))),
    Preset(name: "Cut", steps: chord(.ctrl, key("x"))),
    Preset(name: "Undo", steps: chord(.ctrl, key("z"))),
    Preset(name: "Redo", steps: chord(.ctrl, key("y"))),
    Preset(name: "Select All", steps: chord(.ctrl, key("a"))),
    Preset(name: "Save", steps: chord(.ctrl, key("s"))),
    Preset(name: "Find", steps: chord(.ctrl, key("f"))),
    Preset(name: "Switch App", steps: chord(.alt, .tab)),
    Preset(name: "Close Window", steps: chord(.alt, HIDKey.f(4)!)),
    Preset(name: "Show Desktop", steps: chord(.win, key("d"))),
    Preset(name: "Run", steps: chord(.win, key("r"))),
    Preset(name: "Screenshot", steps: chord([.win, .shift], key("s"))),
    Preset(name: "Lock", steps: chord(.win, key("l"))),
    Preset(name: "Task Manager", steps: chord([.ctrl, .shift], .escape)),
  ]

  static let mac: [Preset] = [
    Preset(name: "Copy", steps: chord(.cmd, key("c"))),
    Preset(name: "Paste", steps: chord(.cmd, key("v"))),
    Preset(name: "Cut", steps: chord(.cmd, key("x"))),
    Preset(name: "Undo", steps: chord(.cmd, key("z"))),
    Preset(name: "Redo", steps: chord([.cmd, .shift], key("z"))),
    Preset(name: "Select All", steps: chord(.cmd, key("a"))),
    Preset(name: "Save", steps: chord(.cmd, key("s"))),
    Preset(name: "Find", steps: chord(.cmd, key("f"))),
    Preset(name: "Switch App", steps: chord(.cmd, .tab)),
    Preset(name: "Quit App", steps: chord(.cmd, key("q"))),
    Preset(name: "Spotlight", steps: chord(.cmd, .space)),
    Preset(name: "Screenshot", steps: chord([.cmd, .shift], key("4"))),
    Preset(name: "Lock", steps: chord([.ctrl, .cmd], key("q"))),
    Preset(name: "Force Quit", steps: chord([.cmd, .option], .escape)),
  ]
}
