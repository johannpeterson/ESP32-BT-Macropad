import CoreTransferable
import Foundation
import SwiftData
import UniformTypeIdentifiers

/// A JSON snapshot of all screens and buttons, for export/import.
///
/// The format is deliberately readable and independent of the SwiftData
/// schema, e.g.
///   {"type": "text", "text": "Hello"}
///   {"type": "key", "modifiers": ["ctrl", "shift"], "usage": 41}
struct Backup: Codable, Sendable {
  static let formatID = "bt-macropad-backup"
  static let currentVersion = 1

  var format = Backup.formatID
  var version = Backup.currentVersion
  var exportedAt = Date.now
  var screens: [Screen]

  struct Screen: Codable, Sendable {
    var name: String
    var platform: Platform
    var buttons: [Button]
  }

  struct Button: Codable, Sendable {
    var label: String
    var color: String
    var steps: [Step]
  }

  struct Step: Codable, Sendable {
    var type: String
    var text: String?
    var modifiers: [String]?
    var usage: UInt8?

    private static let modifierNames: [(String, Modifiers)] = [
      ("ctrl", .ctrl), ("shift", .shift), ("alt", .alt), ("gui", .gui),
    ]

    init(_ step: MacroStep) {
      switch step {
      case .text(let s):
        type = "text"
        text = s
      case .chord(let mods, let key):
        type = "key"
        modifiers = Self.modifierNames.filter { mods.contains($0.1) }.map(\.0)
        usage = key.usage
      }
    }

    func macroStep() throws(BackupError) -> MacroStep {
      switch type {
      case "text":
        guard let text else { throw .invalid("text step without text") }
        return .text(text)
      case "key":
        var mods: Modifiers = []
        for name in modifiers ?? [] {
          guard let m = Self.modifierNames.first(where: { $0.0 == name })?.1 else {
            throw .invalid("unknown modifier \"\(name)\"")
          }
          mods.insert(m)
        }
        return .chord(mods, HIDKey(usage: usage ?? 0))
      default:
        throw .invalid("unknown step type \"\(type)\"")
      }
    }
  }

  enum BackupError: Error, LocalizedError {
    case notABackup
    case newerVersion(Int)
    case invalid(String)

    var errorDescription: String? {
      switch self {
      case .notABackup: "This file isn't a Macropad backup."
      case .newerVersion(let v): "This backup (version \(v)) is from a newer version of the app."
      case .invalid(let why): "The backup is damaged: \(why)."
      }
    }
  }

  // MARK: - Snapshot and restore

  @MainActor
  init(screens: [MacroScreen]) {
    self.screens = screens.sorted { $0.order < $1.order }.map { s in
      Screen(name: s.name, platform: s.platform, buttons: s.sortedButtons.map { b in
        Button(label: b.label, color: b.color.rawValue, steps: b.steps.map(Step.init))
      })
    }
  }

  var buttonCount: Int { screens.reduce(0) { $0 + $1.buttons.count } }

  func encoded() throws -> Data {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    encoder.dateEncodingStrategy = .iso8601
    return try encoder.encode(self)
  }

  /// Decodes and fully validates a backup, so a bad file is rejected before
  /// anything is changed.
  static func decode(_ data: Data) throws -> Backup {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .iso8601
    struct Header: Decodable { var format: String?; var version: Int? }
    guard let header = try? decoder.decode(Header.self, from: data),
          header.format == formatID, let version = header.version else {
      throw BackupError.notABackup
    }
    guard version <= currentVersion else { throw BackupError.newerVersion(version) }

    let backup: Backup
    do {
      backup = try decoder.decode(Backup.self, from: data)
    } catch {
      throw BackupError.invalid("unreadable JSON")
    }
    guard !backup.screens.isEmpty else { throw BackupError.invalid("it has no screens") }
    for screen in backup.screens {
      for button in screen.buttons {
        let steps = try button.steps.map { try $0.macroStep() }
        do {
          _ = try MacroEncoder.payload(for: steps)
        } catch {
          throw BackupError.invalid("button “\(button.label)”: \(error.description)")
        }
      }
    }
    return backup
  }

  /// Adds the backup's screens after the existing ones, or replaces them all.
  /// Returns the first inserted screen.
  @MainActor
  @discardableResult
  func restore(into context: ModelContext, replacingExisting: Bool) throws -> MacroScreen? {
    let existing = try context.fetch(FetchDescriptor<MacroScreen>())
    var nextOrder = (existing.map(\.order).max() ?? -1) + 1
    if replacingExisting {
      for s in existing { context.delete(s) }
      nextOrder = 0
    }

    var first: MacroScreen?
    for screen in screens {
      let s = MacroScreen(name: screen.name, platform: screen.platform, order: nextOrder)
      nextOrder += 1
      context.insert(s)
      first = first ?? s
      for (i, button) in screen.buttons.enumerated() {
        let b = MacroButton(
          label: button.label,
          color: ButtonColor(rawValue: button.color) ?? .blue,
          steps: try button.steps.map { try $0.macroStep() },
          order: i)
        context.insert(b)
        b.screen = s
      }
    }
    try context.save()
    return first
  }
}

extension Backup: Transferable {
  static var transferRepresentation: some TransferRepresentation {
    DataRepresentation(exportedContentType: .json) { try $0.encoded() }
      .suggestedFileName("Macropad Backup.json")
  }
}
