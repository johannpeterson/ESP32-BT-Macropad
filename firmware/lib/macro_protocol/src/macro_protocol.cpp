#include "macro_protocol.h"

#include <string.h>

namespace macro {

const char* errorName(Error e) {
  switch (e) {
    case Error::None: return "none";
    case Error::FrameTooShort: return "frame_too_short";
    case Error::UnexpectedChunk: return "unexpected_chunk";
    case Error::MsgIdMismatch: return "msg_id_mismatch";
    case Error::TooLarge: return "too_large";
    case Error::BadVersion: return "bad_version";
    case Error::Truncated: return "truncated";
    case Error::UnknownStep: return "unknown_step";
    case Error::BadText: return "bad_text";
    case Error::BadChord: return "bad_chord";
    case Error::StepCountMismatch: return "step_count_mismatch";
  }
  return "unknown";
}

// ---------------------------------------------------------------- framing

FrameAssembler::Result FrameAssembler::fail(Error e) {
  error_ = e;
  inProgress_ = false;
  len_ = 0;
  return Result::Error;
}

FrameAssembler::Result FrameAssembler::feed(const uint8_t* data, size_t len) {
  error_ = Error::None;
  if (len < 2) return fail(Error::FrameTooShort);

  const uint8_t id = data[0];
  const uint8_t flags = data[1];
  const uint8_t* chunk = data + 2;
  const size_t chunkLen = len - 2;

  if (flags & kFlagFirst) {
    // A FIRST frame always starts over, abandoning any stale partial message.
    inProgress_ = true;
    msgId_ = id;
    len_ = 0;
  } else if (!inProgress_) {
    return fail(Error::UnexpectedChunk);
  } else if (id != msgId_) {
    return fail(Error::MsgIdMismatch);
  }

  if (len_ + chunkLen > kMaxMacroBytes) return fail(Error::TooLarge);
  memcpy(buf_ + len_, chunk, chunkLen);
  len_ += chunkLen;

  if (flags & kFlagLast) {
    inProgress_ = false;
    return Result::Complete;
  }
  return Result::Incomplete;
}

// ---------------------------------------------------------------- payload

Error validate(const uint8_t* payload, size_t len) {
  if (len < 2) return Error::Truncated;
  if (payload[0] != kProtocolVersion) return Error::BadVersion;
  const uint8_t expected = payload[1];

  const uint8_t* p = payload + 2;
  const uint8_t* end = payload + len;
  unsigned count = 0;

  while (p < end) {
    const uint8_t type = *p++;
    if (type == kStepText) {
      if (end - p < 2) return Error::Truncated;
      const uint16_t n = p[0] | (p[1] << 8);
      p += 2;
      if (end - p < n) return Error::Truncated;
      for (uint16_t i = 0; i < n; i++) {
        uint8_t m, u;
        if (!asciiToHid(static_cast<char>(p[i]), m, u)) return Error::BadText;
      }
      p += n;
    } else if (type == kStepChord) {
      if (end - p < 2) return Error::Truncated;
      const uint8_t mods = p[0];
      const uint8_t usage = p[1];
      p += 2;
      // usage 0 is allowed only as a modifier-only tap (e.g. the Win key).
      // 0xE0-0xE7 are modifiers themselves and belong in the mask.
      if (usage == 0 && mods == 0) return Error::BadChord;
      if (usage >= 0xE0) return Error::BadChord;
    } else {
      return Error::UnknownStep;
    }
    count++;
  }

  if (count != expected) return Error::StepCountMismatch;
  return Error::None;
}

StepReader::StepReader(const uint8_t* payload, size_t len)
    : p_(payload + 2), end_(payload + len) {}

bool StepReader::next(Step& out) {
  if (p_ >= end_) return false;
  out = Step{};
  out.type = *p_++;
  if (out.type == kStepText) {
    out.textLen = p_[0] | (p_[1] << 8);
    out.text = reinterpret_cast<const char*>(p_ + 2);
    p_ += 2 + out.textLen;
  } else {
    out.modifiers = p_[0];
    out.usage = p_[1];
    p_ += 2;
  }
  return true;
}

// ---------------------------------------------------------------- keymap

namespace {

constexpr uint8_t S = 0x80;  // marker: needs Shift

// Index = ASCII code - 0x20. Low 7 bits = HID usage, high bit = Shift.
const uint8_t kUsAscii[95] = {
    0x2C,      // ' '
    0x1E | S,  // !
    0x34 | S,  // "
    0x20 | S,  // #
    0x21 | S,  // $
    0x22 | S,  // %
    0x24 | S,  // &
    0x34,      // '
    0x26 | S,  // (
    0x27 | S,  // )
    0x25 | S,  // *
    0x2E | S,  // +
    0x36,      // ,
    0x2D,      // -
    0x37,      // .
    0x38,      // /
    0x27,      // 0
    0x1E, 0x1F, 0x20, 0x21, 0x22, 0x23, 0x24, 0x25, 0x26,  // 1-9
    0x33 | S,  // :
    0x33,      // ;
    0x36 | S,  // <
    0x2E,      // =
    0x37 | S,  // >
    0x38 | S,  // ?
    0x1F | S,  // @
    // A-Z
    0x04 | S, 0x05 | S, 0x06 | S, 0x07 | S, 0x08 | S, 0x09 | S, 0x0A | S,
    0x0B | S, 0x0C | S, 0x0D | S, 0x0E | S, 0x0F | S, 0x10 | S, 0x11 | S,
    0x12 | S, 0x13 | S, 0x14 | S, 0x15 | S, 0x16 | S, 0x17 | S, 0x18 | S,
    0x19 | S, 0x1A | S, 0x1B | S, 0x1C | S, 0x1D | S,
    0x2F,      // [
    0x31,      // backslash
    0x30,      // ]
    0x23 | S,  // ^
    0x2D | S,  // _
    0x35,      // `
    // a-z
    0x04, 0x05, 0x06, 0x07, 0x08, 0x09, 0x0A, 0x0B, 0x0C, 0x0D, 0x0E, 0x0F,
    0x10, 0x11, 0x12, 0x13, 0x14, 0x15, 0x16, 0x17, 0x18, 0x19, 0x1A, 0x1B,
    0x1C, 0x1D,
    0x2F | S,  // {
    0x31 | S,  // |
    0x30 | S,  // }
    0x35 | S,  // ~
};

}  // namespace

bool asciiToHid(char c, uint8_t& modifiers, uint8_t& usage) {
  const unsigned char uc = static_cast<unsigned char>(c);
  if (uc < 0x20 || uc > 0x7E) return false;
  const uint8_t v = kUsAscii[uc - 0x20];
  usage = v & 0x7F;
  modifiers = (v & S) ? kModLeftShift : 0;
  return true;
}

}  // namespace macro
