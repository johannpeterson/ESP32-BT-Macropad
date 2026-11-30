#include <string.h>
#include <unity.h>

#include <vector>

#include "macro_protocol.h"

using namespace macro;

void setUp() {}
void tearDown() {}

static std::vector<uint8_t> frame(uint8_t id, uint8_t flags,
                                  std::vector<uint8_t> chunk) {
  std::vector<uint8_t> f = {id, flags};
  f.insert(f.end(), chunk.begin(), chunk.end());
  return f;
}

// Payload: "Hi" then Ctrl+Shift+Esc
static const std::vector<uint8_t> kSample = {
    1, 2,                         // version, step_count
    0x01, 2, 0, 'H', 'i',         // TEXT "Hi"
    0x02, 0x03, 0x29,             // CHORD Ctrl+Shift, Escape
};

static FrameAssembler asmblr;

void test_single_frame() {
  auto f = frame(7, kFlagFirst | kFlagLast, kSample);
  TEST_ASSERT_EQUAL(FrameAssembler::Result::Complete,
                    asmblr.feed(f.data(), f.size()));
  TEST_ASSERT_EQUAL_UINT8(7, asmblr.msgId());
  TEST_ASSERT_EQUAL(kSample.size(), asmblr.payloadLen());
  TEST_ASSERT_EQUAL_MEMORY(kSample.data(), asmblr.payload(), kSample.size());
}

void test_chunked() {
  std::vector<uint8_t> a(kSample.begin(), kSample.begin() + 4);
  std::vector<uint8_t> b(kSample.begin() + 4, kSample.end());
  auto f1 = frame(9, kFlagFirst, a);
  auto f2 = frame(9, kFlagLast, b);
  TEST_ASSERT_EQUAL(FrameAssembler::Result::Incomplete,
                    asmblr.feed(f1.data(), f1.size()));
  TEST_ASSERT_EQUAL(FrameAssembler::Result::Complete,
                    asmblr.feed(f2.data(), f2.size()));
  TEST_ASSERT_EQUAL_MEMORY(kSample.data(), asmblr.payload(), kSample.size());
}

void test_orphan_chunk_rejected() {
  FrameAssembler fresh;
  auto f = frame(1, kFlagLast, {1, 0});
  TEST_ASSERT_EQUAL(FrameAssembler::Result::Error, fresh.feed(f.data(), f.size()));
  TEST_ASSERT_EQUAL(Error::UnexpectedChunk, fresh.error());
}

void test_msg_id_mismatch() {
  auto f1 = frame(1, kFlagFirst, {1});
  auto f2 = frame(2, kFlagLast, {0});
  asmblr.feed(f1.data(), f1.size());
  TEST_ASSERT_EQUAL(FrameAssembler::Result::Error, asmblr.feed(f2.data(), f2.size()));
  TEST_ASSERT_EQUAL(Error::MsgIdMismatch, asmblr.error());
}

void test_first_restarts_stale_message() {
  auto stale = frame(1, kFlagFirst, {0xAA, 0xBB});
  auto fresh = frame(2, kFlagFirst | kFlagLast, kSample);
  asmblr.feed(stale.data(), stale.size());
  TEST_ASSERT_EQUAL(FrameAssembler::Result::Complete,
                    asmblr.feed(fresh.data(), fresh.size()));
  TEST_ASSERT_EQUAL(kSample.size(), asmblr.payloadLen());
}

void test_too_large() {
  std::vector<uint8_t> big(kMaxMacroBytes, 0);
  auto f1 = frame(3, kFlagFirst, big);
  auto f2 = frame(3, kFlagLast, {0});
  TEST_ASSERT_EQUAL(FrameAssembler::Result::Incomplete,
                    asmblr.feed(f1.data(), f1.size()));
  TEST_ASSERT_EQUAL(FrameAssembler::Result::Error, asmblr.feed(f2.data(), f2.size()));
  TEST_ASSERT_EQUAL(Error::TooLarge, asmblr.error());
}

void test_validate_ok_and_read() {
  TEST_ASSERT_EQUAL(Error::None, validate(kSample.data(), kSample.size()));
  StepReader r(kSample.data(), kSample.size());
  Step s;
  TEST_ASSERT_TRUE(r.next(s));
  TEST_ASSERT_EQUAL_UINT8(kStepText, s.type);
  TEST_ASSERT_EQUAL_UINT16(2, s.textLen);
  TEST_ASSERT_EQUAL_MEMORY("Hi", s.text, 2);
  TEST_ASSERT_TRUE(r.next(s));
  TEST_ASSERT_EQUAL_UINT8(kStepChord, s.type);
  TEST_ASSERT_EQUAL_UINT8(0x03, s.modifiers);
  TEST_ASSERT_EQUAL_UINT8(0x29, s.usage);
  TEST_ASSERT_FALSE(r.next(s));
}

void test_validate_errors() {
  std::vector<uint8_t> p;

  p = {2, 0};
  TEST_ASSERT_EQUAL(Error::BadVersion, validate(p.data(), p.size()));

  p = {1, 1, 0x01, 5, 0, 'a'};
  TEST_ASSERT_EQUAL(Error::Truncated, validate(p.data(), p.size()));

  p = {1, 1, 0x01, 1, 0, '\n'};
  TEST_ASSERT_EQUAL(Error::BadText, validate(p.data(), p.size()));

  p = {1, 1, 0x02, 0, 0};
  TEST_ASSERT_EQUAL(Error::BadChord, validate(p.data(), p.size()));

  p = {1, 1, 0x02, 0, 0xE3};
  TEST_ASSERT_EQUAL(Error::BadChord, validate(p.data(), p.size()));

  p = {1, 1, 0x09};
  TEST_ASSERT_EQUAL(Error::UnknownStep, validate(p.data(), p.size()));

  p = {1, 3, 0x02, 0x08, 0};  // GUI-only tap is valid, but count is wrong
  TEST_ASSERT_EQUAL(Error::StepCountMismatch, validate(p.data(), p.size()));
}

void test_keymap() {
  uint8_t m, u;
  TEST_ASSERT_TRUE(asciiToHid('a', m, u));
  TEST_ASSERT_EQUAL_UINT8(0, m);
  TEST_ASSERT_EQUAL_UINT8(0x04, u);
  TEST_ASSERT_TRUE(asciiToHid('Z', m, u));
  TEST_ASSERT_EQUAL_UINT8(kModLeftShift, m);
  TEST_ASSERT_EQUAL_UINT8(0x1D, u);
  TEST_ASSERT_TRUE(asciiToHid('0', m, u));
  TEST_ASSERT_EQUAL_UINT8(0x27, u);
  TEST_ASSERT_TRUE(asciiToHid('@', m, u));
  TEST_ASSERT_EQUAL_UINT8(kModLeftShift, m);
  TEST_ASSERT_EQUAL_UINT8(0x1F, u);
  TEST_ASSERT_TRUE(asciiToHid('~', m, u));
  TEST_ASSERT_EQUAL_UINT8(kModLeftShift, m);
  TEST_ASSERT_EQUAL_UINT8(0x35, u);
  TEST_ASSERT_TRUE(asciiToHid('\\', m, u));
  TEST_ASSERT_EQUAL_UINT8(0, m);
  TEST_ASSERT_EQUAL_UINT8(0x31, u);
  TEST_ASSERT_FALSE(asciiToHid('\t', m, u));
  TEST_ASSERT_FALSE(asciiToHid((char)0xE9, m, u));
}

int main() {
  UNITY_BEGIN();
  RUN_TEST(test_single_frame);
  RUN_TEST(test_chunked);
  RUN_TEST(test_orphan_chunk_rejected);
  RUN_TEST(test_msg_id_mismatch);
  RUN_TEST(test_first_restarts_stale_message);
  RUN_TEST(test_too_large);
  RUN_TEST(test_validate_ok_and_read);
  RUN_TEST(test_validate_errors);
  RUN_TEST(test_keymap);
  return UNITY_END();
}
