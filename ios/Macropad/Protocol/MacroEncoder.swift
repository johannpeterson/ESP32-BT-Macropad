import Foundation

/// Encodes macros into the wire format the firmware expects.
/// Must stay in sync with firmware/lib/macro_protocol (see DESIGN.md).
enum MacroEncoder {
  static let protocolVersion: UInt8 = 1
  static let maxPayloadBytes = 2048
  static let flagFirst: UInt8 = 0x01
  static let flagLast: UInt8 = 0x02

  enum EncodeError: Error, Equatable, CustomStringConvertible {
    case unsupportedCharacter(Character)
    case emptyChord
    case tooManySteps
    case tooLarge

    var description: String {
      switch self {
      case .unsupportedCharacter(let c): "Can't type \"\(c)\": only plain ASCII is supported"
      case .emptyChord: "A key combination needs a key or a modifier"
      case .tooManySteps: "A macro can have at most 255 steps"
      case .tooLarge: "Macro is too long (max \(maxPayloadBytes) bytes)"
      }
    }
  }

  /// Builds the payload: [version][step_count] then each step.
  static func payload(for steps: [MacroStep]) throws(EncodeError) -> Data {
    // Empty text steps carry nothing; drop them so they don't count as steps.
    let steps = steps.filter { if case .text(let s) = $0 { !s.isEmpty } else { true } }
    guard steps.count <= 255 else { throw .tooManySteps }

    var out = Data([protocolVersion, UInt8(steps.count)])
    for step in steps {
      switch step {
      case .text(let s):
        for c in s where !isTypeable(c) { throw .unsupportedCharacter(c) }
        let bytes = Array(s.utf8)
        guard bytes.count <= maxPayloadBytes else { throw .tooLarge }
        out.append(0x01)
        out.append(UInt8(bytes.count & 0xFF))
        out.append(UInt8(bytes.count >> 8))
        out.append(contentsOf: bytes)
      case .chord(let mods, let key):
        guard mods.rawValue != 0 || key.usage != 0 else { throw .emptyChord }
        out.append(contentsOf: [0x02, mods.rawValue, key.usage])
      }
    }
    guard out.count <= maxPayloadBytes else { throw .tooLarge }
    return out
  }

  /// Splits a payload into writes of at most `maxFrameLength` bytes, each with
  /// a [msg_id][flags] header.
  static func frames(for payload: Data, messageId: UInt8, maxFrameLength: Int) -> [Data] {
    let chunkSize = max(1, maxFrameLength - 2)
    var frames: [Data] = []
    var offset = payload.startIndex
    repeat {
      let end = min(offset + chunkSize, payload.endIndex)
      var flags: UInt8 = 0
      if offset == payload.startIndex { flags |= flagFirst }
      if end == payload.endIndex { flags |= flagLast }
      var frame = Data([messageId, flags])
      frame.append(payload[offset..<end])
      frames.append(frame)
      offset = end
    } while offset < payload.endIndex
    return frames
  }

  /// Number of key taps the firmware will perform, for estimating typing time.
  static func keystrokeCount(_ steps: [MacroStep]) -> Int {
    steps.reduce(0) { n, step in
      if case .text(let s) = step { n + s.utf8.count } else { n + 1 }
    }
  }

  /// Printable ASCII only (0x20-0x7E), matching the firmware's US keymap.
  static func isTypeable(_ c: Character) -> Bool {
    guard c.unicodeScalars.count == 1, let v = c.unicodeScalars.first?.value else { return false }
    return (0x20...0x7E).contains(v)
  }
}
