import Foundation
import SwiftData
import Testing
@testable import Macropad

@MainActor
struct ModelTests {
  @Test func chordLabelsPerPlatform() {
    #expect(Platform.mac.describeChord([.cmd, .shift], HIDKey.character("4")!) == "⇧⌘4")
    #expect(Platform.mac.describeChord(.option, .space) == "⌥Space")
    #expect(Platform.windows.describeChord([.ctrl, .shift], .escape) == "Ctrl+Shift+Esc")
    #expect(Platform.windows.describeChord([.shift, .win], HIDKey.character("s")!) == "Win+Shift+S")
    #expect(Platform.windows.describeChord(.win, .none) == "Win")
    #expect(Platform.mac.describeChord([], .enter) == "Return")
  }

  @Test func sanitizerReplacesSmartPunctuation() {
    #expect(TextSanitizer.clean("It’s “quoted” — ok…") == "It's \"quoted\" -- ok...")
    #expect(TextSanitizer.clean("plain") == "plain")
  }

  @Test func presetsAllEncode() throws {
    for p in Platform.allCases {
      for preset in p.presets {
        _ = try MacroEncoder.payload(for: preset.steps)
      }
    }
  }

  @Test func buttonStepsRoundTripAndSeedWorks() throws {
    let container = try ModelContainer(
      for: MacroScreen.self, MacroButton.self,
      configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    let context = container.mainContext

    SeedData.insertIfEmpty(context)
    SeedData.insertIfEmpty(context)  // second call must not duplicate

    let screens = try context.fetch(FetchDescriptor<MacroScreen>(sortBy: [SortDescriptor(\.order)]))
    #expect(screens.map(\.name) == ["Windows", "Mac"])
    #expect(screens[1].platform == .mac)

    let hello = try #require(screens[0].sortedButtons.last)
    #expect(hello.label == "Hello")
    #expect(hello.steps == [.text("Hello"), .chord([], .enter)])
    for screen in screens {
      for b in screen.buttons { #expect(!b.steps.isEmpty, "\(b.label) has no steps") }
    }
  }

  @Test func movingScreensRenumbersOrder() {
    let screens = ["A", "B", "C", "D"].enumerated().map {
      MacroScreen(name: $1, platform: .windows, order: $0)
    }
    MacroScreen.move(screens, fromOffsets: [3], toOffset: 0)
    #expect(screens.sorted { $0.order < $1.order }.map(\.name) == ["D", "A", "B", "C"])
    #expect(screens.map(\.order) == [1, 2, 3, 0])
  }

  @Test func keyCatalogHasUniqueUsages() {
    let all = KeyCatalog.sections.flatMap(\.keys).map(\.key.usage)
    #expect(Set(all).count == all.count)
    #expect(KeyCatalog.name(for: HIDKey(usage: 0x3A), on: .windows) == "F1")
  }
}
