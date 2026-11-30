import Foundation
import Testing
@testable import Macropad

/// Byte-for-byte checks against frames that were verified on real hardware
/// (see firmware/README.md).
struct MacroEncoderTests {
  private func hex(_ d: Data) -> String { d.map { String(format: "%02X", $0) }.joined() }

  @Test func helloEnterMatchesFirmwareExample() throws {
    let payload = try MacroEncoder.payload(for: [.text("Hello"), .chord([], .enter)])
    let frames = MacroEncoder.frames(for: payload, messageId: 1, maxFrameLength: 512)
    #expect(frames.map(hex) == ["0103010201050048656C6C6F020028"])
  }

  @Test func optionSpaceMatchesFirmwareExample() throws {
    let payload = try MacroEncoder.payload(for: [.chord(.option, .space)])
    let frames = MacroEncoder.frames(for: payload, messageId: 4, maxFrameLength: 512)
    #expect(frames.map(hex) == ["0403010102042C"])
  }

  @Test func winRUsesGuiModifier() throws {
    let payload = try MacroEncoder.payload(for: [.chord(.win, HIDKey.character("R")!)])
    #expect(hex(payload) == "0101020815")
  }

  @Test func chunksLongPayloads() throws {
    let text = String(repeating: "a", count: 100)
    let payload = try MacroEncoder.payload(for: [.text(text)])  // 2 + 3 + 100 = 105 bytes
    let frames = MacroEncoder.frames(for: payload, messageId: 9, maxFrameLength: 20)
    #expect(frames.count == 6)  // 18 payload bytes per frame
    #expect(frames.first?[1] == MacroEncoder.flagFirst)
    #expect(frames.last?[1] == MacroEncoder.flagLast)
    #expect(frames.dropFirst().dropLast().allSatisfy { $0[1] == 0 })
    #expect(frames.allSatisfy { $0[0] == 9 && $0.count <= 20 })
    #expect(Data(frames.flatMap { $0.dropFirst(2) }) == payload)
  }

  @Test func emptyMacroIsOneFrame() throws {
    let payload = try MacroEncoder.payload(for: [])
    let frames = MacroEncoder.frames(for: payload, messageId: 1, maxFrameLength: 512)
    #expect(frames.map(hex) == ["0103" + "0100"])
  }

  @Test func dropsEmptyTextSteps() throws {
    let payload = try MacroEncoder.payload(for: [.text(""), .chord([], .tab)])
    #expect(hex(payload) == "010102002B")
  }

  @Test func rejectsNonASCII() {
    #expect(throws: MacroEncoder.EncodeError.unsupportedCharacter("é")) {
      try MacroEncoder.payload(for: [.text("café")])
    }
    #expect(throws: MacroEncoder.EncodeError.self) {
      try MacroEncoder.payload(for: [.text("line\nbreak")])
    }
  }

  @Test func rejectsEmptyChordAndOversize() {
    #expect(throws: MacroEncoder.EncodeError.emptyChord) {
      try MacroEncoder.payload(for: [.chord([], .none)])
    }
    #expect(throws: MacroEncoder.EncodeError.tooLarge) {
      try MacroEncoder.payload(for: [.text(String(repeating: "x", count: 2100))])
    }
  }

  @Test func keyHelpers() {
    #expect(HIDKey.character("a")?.usage == 0x04)
    #expect(HIDKey.character("Z")?.usage == 0x1D)
    #expect(HIDKey.character("0")?.usage == 0x27)
    #expect(HIDKey.character("!") == nil)
    #expect(HIDKey.f(1)?.usage == 0x3A)
    #expect(HIDKey.f(12)?.usage == 0x45)
    #expect(HIDKey.f(13)?.usage == 0x68)
    #expect(HIDKey.f(25) == nil)
  }
}
