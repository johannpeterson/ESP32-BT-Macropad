import Foundation
import SwiftData
import Testing
@testable import Macropad

@MainActor
struct BackupTests {
  private func makeContext() throws -> ModelContext {
    let container = try ModelContainer(
      for: MacroScreen.self, MacroButton.self,
      configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    return ModelContext(container)
  }

  private func screens(_ context: ModelContext) throws -> [MacroScreen] {
    try context.fetch(FetchDescriptor<MacroScreen>(sortBy: [SortDescriptor(\.order)]))
  }

  @Test func roundTripPreservesEverything() throws {
    let source = try makeContext()
    SeedData.insertIfEmpty(source)
    let original = try screens(source)

    let data = try Backup(screens: original).encoded()
    let restored = try Backup.decode(data)

    let target = try makeContext()
    try restored.restore(into: target, replacingExisting: false)
    let copy = try screens(target)

    #expect(copy.map(\.name) == original.map(\.name))
    #expect(copy.map(\.platform) == original.map(\.platform))
    for (a, b) in zip(original, copy) {
      #expect(a.sortedButtons.map(\.label) == b.sortedButtons.map(\.label))
      #expect(a.sortedButtons.map(\.color) == b.sortedButtons.map(\.color))
      #expect(a.sortedButtons.map(\.steps) == b.sortedButtons.map(\.steps))
    }
  }

  @Test func addAppendsAndReplaceReplaces() throws {
    let context = try makeContext()
    SeedData.insertIfEmpty(context)
    let backup = Backup(screens: try screens(context))

    try backup.restore(into: context, replacingExisting: false)
    #expect(try screens(context).map(\.name) == ["Windows", "Mac", "Windows", "Mac"])
    #expect(try screens(context).map(\.order) == [0, 1, 2, 3])

    try backup.restore(into: context, replacingExisting: true)
    #expect(try screens(context).map(\.name) == ["Windows", "Mac"])
    #expect(try context.fetchCount(FetchDescriptor<MacroButton>()) == backup.buttonCount)
  }

  @Test func jsonIsReadable() throws {
    let context = try makeContext()
    let s = MacroScreen(name: "Test", platform: .windows, order: 0)
    context.insert(s)
    let b = MacroButton(label: "TM", color: .red, steps: [.text("hi"), .chord([.ctrl, .shift], .escape)], order: 0)
    context.insert(b)
    b.screen = s

    let json = try #require(String(data: Backup(screens: [s]).encoded(), encoding: .utf8))
    #expect(json.contains(#""format" : "bt-macropad-backup""#))
    #expect(json.contains(#""platform" : "windows""#))
    #expect(json.contains(#""text" : "hi""#))
    #expect(json.contains(#""modifiers" : ["#))
    #expect(json.contains(#""usage" : 41"#))
  }

  /// examples/sample-backup.json must stay importable.
  @Test func sampleBackupImports() throws {
    let url = URL(filePath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
      .appending(path: "examples/sample-backup.json")
    let backup = try Backup.decode(Data(contentsOf: url))
    #expect(backup.screens.map(\.name) == ["Windows", "Mac", "Text & Editing", "Terminal"])

    let context = try makeContext()
    try backup.restore(into: context, replacingExisting: true)
    let restored = try screens(context)
    #expect(restored.count == 4)
    #expect(try context.fetchCount(FetchDescriptor<MacroButton>()) == backup.buttonCount)

    let lineEnd = try #require(restored[3].sortedButtons.first { $0.label == "Line End" })
    #expect(Platform.mac.summarize(lineEnd.steps) == "⌃E")
    let snip = try #require(restored[0].sortedButtons.first { $0.label == "Snip" })
    #expect(Platform.windows.summarize(snip.steps) == "Win+Shift+S")
  }

  /// examples/templates/*.json must stay importable.
  @Test(arguments: ["mac", "windows"]) func templatesImport(platform: String) throws {
    let url = URL(filePath: #filePath)
      .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
      .appending(path: "examples/templates/\(platform)-text-screen.json")
    let backup = try Backup.decode(Data(contentsOf: url))
    #expect(backup.screens.count == 1)
    #expect(backup.screens[0].platform.rawValue == platform)
    #expect(backup.buttonCount == 12)
    #expect(backup.screens[0].buttons.allSatisfy { $0.label.count <= 20 })
  }

  @Test func rejectsBadFiles() {
    #expect(throws: Backup.BackupError.self) { try Backup.decode(Data("{}".utf8)) }
    #expect(throws: Backup.BackupError.self) { try Backup.decode(Data("not json".utf8)) }

    let newer = #"{"format":"bt-macropad-backup","version":99,"screens":[]}"#
    #expect(throws: Backup.BackupError.self) { try Backup.decode(Data(newer.utf8)) }

    let empty = #"{"format":"bt-macropad-backup","version":1,"exportedAt":"2026-01-01T00:00:00Z","screens":[]}"#
    #expect(throws: Backup.BackupError.self) { try Backup.decode(Data(empty.utf8)) }

    let badText = #"""
    {"format":"bt-macropad-backup","version":1,"exportedAt":"2026-01-01T00:00:00Z",
     "screens":[{"name":"S","platform":"mac","buttons":[
       {"label":"B","color":"blue","steps":[{"type":"text","text":"café"}]}]}]}
    """#
    #expect(throws: Backup.BackupError.self) { try Backup.decode(Data(badText.utf8)) }

    let badMod = #"""
    {"format":"bt-macropad-backup","version":1,"exportedAt":"2026-01-01T00:00:00Z",
     "screens":[{"name":"S","platform":"mac","buttons":[
       {"label":"B","color":"blue","steps":[{"type":"key","modifiers":["hyper"],"usage":4}]}]}]}
    """#
    #expect(throws: Backup.BackupError.self) { try Backup.decode(Data(badMod.utf8)) }
  }
}
