import Foundation
import SwiftData
import SwiftUI

/// A page of buttons, meant for one kind of computer.
@Model
final class MacroScreen {
  var uuid: UUID = UUID()
  var name: String = ""
  var platformRaw: String = Platform.windows.rawValue
  var order: Int = 0
  @Relationship(deleteRule: .cascade, inverse: \MacroButton.screen)
  var buttons: [MacroButton] = []

  init(name: String, platform: Platform, order: Int) {
    self.name = name
    self.platformRaw = platform.rawValue
    self.order = order
  }

  var platform: Platform {
    get { Platform(rawValue: platformRaw) ?? .windows }
    set { platformRaw = newValue.rawValue }
  }

  var sortedButtons: [MacroButton] { buttons.sorted { $0.order < $1.order } }

  /// Moves screens like `Array.move(fromOffsets:toOffset:)` and renumbers
  /// `order` to match. `screens` must already be sorted by `order`.
  static func move(_ screens: [MacroScreen], fromOffsets source: IndexSet, toOffset destination: Int) {
    var reordered = screens
    reordered.move(fromOffsets: source, toOffset: destination)
    for (i, s) in reordered.enumerated() where s.order != i { s.order = i }
  }
}

/// One button: a short label and the keystrokes it sends.
@Model
final class MacroButton {
  var uuid: UUID = UUID()
  var label: String = ""
  var colorRaw: String = ButtonColor.blue.rawValue
  var order: Int = 0
  /// JSON-encoded [MacroStep]; SwiftData doesn't store enums with payloads well.
  var stepsData: Data = Data()
  var screen: MacroScreen?

  init(label: String, color: ButtonColor, steps: [MacroStep], order: Int) {
    self.label = label
    self.colorRaw = color.rawValue
    self.order = order
    self.steps = steps
  }

  var steps: [MacroStep] {
    get { (try? JSONDecoder().decode([MacroStep].self, from: stepsData)) ?? [] }
    set { stepsData = (try? JSONEncoder().encode(newValue)) ?? Data() }
  }

  var color: ButtonColor {
    get { ButtonColor(rawValue: colorRaw) ?? .blue }
    set { colorRaw = newValue.rawValue }
  }
}

enum ButtonColor: String, CaseIterable, Identifiable, Codable {
  case blue, teal, green, yellow, orange, red, pink, purple, gray
  var id: Self { self }

  var color: Color {
    switch self {
    case .blue: .blue
    case .teal: .teal
    case .green: .green
    case .yellow: .yellow
    case .orange: .orange
    case .red: .red
    case .pink: .pink
    case .purple: .purple
    case .gray: .gray
    }
  }

  /// Label color with enough contrast on this fill.
  var foreground: Color { self == .yellow ? .black : .white }
}

/// Replaces the "smart" punctuation iOS keyboards insert with ASCII the
/// macropad can type.
enum TextSanitizer {
  private static let replacements: [Character: String] = [
    "‘": "'", "’": "'", "‚": "'",
    "“": "\"", "”": "\"", "„": "\"",
    "—": "--", "–": "-",
    "…": "...",
    "\u{00A0}": " ",
  ]

  static func clean(_ s: String) -> String {
    var out = ""
    for c in s { out += replacements[c] ?? String(c) }
    return out
  }
}

enum SeedData {
  /// Creates starter screens on first launch.
  @MainActor
  static func insertIfEmpty(_ context: ModelContext) {
    let count = (try? context.fetchCount(FetchDescriptor<MacroScreen>())) ?? 0
    guard count == 0 else { return }

    func screen(_ name: String, _ platform: Platform, _ order: Int,
                _ items: [(String, ButtonColor, [MacroStep])]) {
      let s = MacroScreen(name: name, platform: platform, order: order)
      context.insert(s)
      for (i, item) in items.enumerated() {
        let b = MacroButton(label: item.0, color: item.1, steps: item.2, order: i)
        context.insert(b)
        b.screen = s
      }
    }
    func preset(_ p: Platform, _ name: String) -> [MacroStep] {
      p.presets.first { $0.name == name }?.steps ?? []
    }

    screen("Windows", .windows, 0, [
      ("Copy", .blue, preset(.windows, "Copy")),
      ("Paste", .blue, preset(.windows, "Paste")),
      ("Undo", .gray, preset(.windows, "Undo")),
      ("Run", .teal, preset(.windows, "Run")),
      ("Snip", .purple, preset(.windows, "Screenshot")),
      ("Task Mgr", .orange, preset(.windows, "Task Manager")),
      ("Lock", .red, preset(.windows, "Lock")),
      ("Hello", .green, [.text("Hello"), .chord([], .enter)]),
    ])
    screen("Mac", .mac, 1, [
      ("Copy", .blue, preset(.mac, "Copy")),
      ("Paste", .blue, preset(.mac, "Paste")),
      ("Undo", .gray, preset(.mac, "Undo")),
      ("Launcher", .teal, [.chord(.option, .space)]),
      ("Screenshot", .purple, preset(.mac, "Screenshot")),
      ("Lock", .red, preset(.mac, "Lock")),
      ("Hello", .green, [.text("Hello"), .chord([], .enter)]),
    ])
    try? context.save()
  }
}
