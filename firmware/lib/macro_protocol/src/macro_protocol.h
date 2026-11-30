// Macro wire protocol: frame reassembly, payload validation, and the US ASCII
// to HID keymap. Pure C++ with no Arduino dependencies so it can be unit-tested
// on the host (`pio test -e native`).
#pragma once

#include <stddef.h>
#include <stdint.h>

namespace macro {

constexpr uint8_t kProtocolVersion = 1;
constexpr size_t kMaxMacroBytes = 2048;

// Frame header: [msg_id:u8][flags:u8][chunk...]
constexpr uint8_t kFlagFirst = 0x01;
constexpr uint8_t kFlagLast = 0x02;

// Step types inside a payload.
constexpr uint8_t kStepText = 0x01;   // [0x01][len:u16 LE][ascii...]
constexpr uint8_t kStepChord = 0x02;  // [0x02][modifier_mask:u8][hid_usage:u8]

// HID modifier bits (same as the first byte of a boot keyboard report).
constexpr uint8_t kModLeftCtrl = 0x01;
constexpr uint8_t kModLeftShift = 0x02;
constexpr uint8_t kModLeftAlt = 0x04;   // Option on macOS
constexpr uint8_t kModLeftGui = 0x08;   // Win on Windows, Cmd on macOS

enum class Error : uint8_t {
  None = 0,
  FrameTooShort,      // write shorter than the 2-byte header
  UnexpectedChunk,    // continuation chunk with no message in progress
  MsgIdMismatch,      // continuation chunk for a different message
  TooLarge,           // reassembled payload exceeds kMaxMacroBytes
  BadVersion,
  Truncated,          // payload ended in the middle of a step
  UnknownStep,
  BadText,            // non-printable / non-ASCII character
  BadChord,           // usage out of range, or empty chord
  StepCountMismatch,  // step_count disagrees with steps present
};

const char* errorName(Error e);

// Reassembles chunked writes into one payload.
class FrameAssembler {
 public:
  enum class Result { Incomplete, Complete, Error };

  // Feed one BLE write. On Complete, payload()/payloadLen()/msgId() are valid
  // until the next feed(). On Error, error() says why and state is reset.
  Result feed(const uint8_t* data, size_t len);

  const uint8_t* payload() const { return buf_; }
  size_t payloadLen() const { return len_; }
  uint8_t msgId() const { return msgId_; }
  Error error() const { return error_; }

 private:
  Result fail(Error e);

  uint8_t buf_[kMaxMacroBytes];
  size_t len_ = 0;
  uint8_t msgId_ = 0;
  bool inProgress_ = false;
  Error error_ = Error::None;
};

struct Step {
  uint8_t type;
  // kStepText
  const char* text;
  uint16_t textLen;
  // kStepChord
  uint8_t modifiers;
  uint8_t usage;
};

// Validates a full payload. Call before typing anything so a malformed macro
// never produces partial output.
Error validate(const uint8_t* payload, size_t len);

// Iterates over the steps of a payload that has already passed validate().
class StepReader {
 public:
  StepReader(const uint8_t* payload, size_t len);
  bool next(Step& out);

 private:
  const uint8_t* p_;
  const uint8_t* end_;
};

// US QWERTY mapping for printable ASCII (0x20-0x7E).
// Returns false for characters outside that range.
bool asciiToHid(char c, uint8_t& modifiers, uint8_t& usage);

}  // namespace macro
