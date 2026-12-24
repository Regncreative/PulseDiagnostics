// A request must always get an answer, also when the answer is larger than a
// frame can be. A Timeline snapshot sends the newest events that fit.

#include "ipc/reply_frame.hpp"

#include "pulse/constants.hpp"

#include <cstdint>
#include <cstdlib>
#include <iostream>
#include <string>
#include <utility>
#include <variant>
#include <vector>

// CI builds Release, where assert() is compiled out; fail loudly instead.
#define CHECK(condition)                                                  \
  do {                                                                    \
    if (!(condition)) {                                                   \
      std::cerr << __FILE__ << ":" << __LINE__ << " CHECK failed: "       \
                << #condition << "\n";                                    \
      std::exit(1);                                                       \
    }                                                                     \
  } while (false)

namespace {

using pulse::kMaxFramePayloadBytes;
namespace ipc = pulse::ipc;

constexpr std::uint64_t kRequestId = 42;

/// Newest first, as the collector sorts them.
ipc::TimelineSnapshot SnapshotOf(std::size_t count, std::size_t message_bytes) {
  ipc::TimelineSnapshot snapshot;
  snapshot.channel = "Windows PowerShell";
  snapshot.requested_limit = 500;
  snapshot.collected_unix_ms = 1'798'047'721'000;
  for (std::size_t i = 0; i < count; ++i) {
    ipc::TimelineEvent event;
    event.record_id = count - i;
    event.message.assign(message_bytes, 'x');
    snapshot.events.push_back(std::move(event));
  }
  return snapshot;
}

ipc::Envelope ReplyWith(ipc::TimelineSnapshot snapshot) {
  ipc::Envelope reply;
  reply.request_id = kRequestId;
  reply.body = std::move(snapshot);
  return reply;
}

ipc::Envelope Decoded(const std::vector<std::uint8_t>& frame) {
  std::vector<std::uint8_t> payload;
  std::size_t consumed = 0;
  std::string error;
  ipc::Envelope env;
  CHECK(ipc::TryDecodeFrame(frame.data(), frame.size(), &payload, &consumed,
                            &error));
  CHECK(ipc::DecodeEnvelope(payload.data(), payload.size(), &env));
  return env;
}

void TestSnapshotThatFitsIsUntouched() {
  ipc::TimelineSnapshot snapshot = SnapshotOf(500, 200);
  CHECK(pulse::DropEventsThatDoNotFit(&snapshot, kMaxFramePayloadBytes) == 0);
  CHECK(snapshot.events.size() == 500);
  CHECK(snapshot.requested_limit == 500);
  CHECK(snapshot.events.front().message.size() == 200);
}

void TestLargeSnapshotKeepsTheNewestEvents() {
  ipc::TimelineSnapshot snapshot = SnapshotOf(500, 5'000);
  const std::size_t dropped =
      pulse::DropEventsThatDoNotFit(&snapshot, kMaxFramePayloadBytes);
  const std::size_t kept = snapshot.events.size();

  CHECK(dropped > 0);
  CHECK(kept + dropped == 500);
  // Nearly everything a frame can take: 2 MB hold 419 messages of 5000 bytes.
  CHECK(kept > 400);
  CHECK(snapshot.events.front().record_id == 500);
  CHECK(snapshot.events.back().record_id == 500 - kept + 1);
  // Tells the app that the log goes on where the snapshot ends.
  CHECK(snapshot.requested_limit == kept);

  std::vector<std::uint8_t> frame;
  CHECK(pulse::EncodeReplyFrame(ReplyWith(std::move(snapshot)), &frame));
  const ipc::Envelope reply = Decoded(frame);
  CHECK(reply.request_id == kRequestId);
  CHECK(std::get<ipc::TimelineSnapshot>(reply.body).events.size() == kept);
}

void TestTheLimitIsNeverExceeded() {
  for (const std::size_t message_bytes : {1u, 127u, 128u, 300u, 16'500u}) {
    for (const std::size_t max_bytes : {20'000u, 20'001u, 65'536u}) {
      ipc::TimelineSnapshot snapshot = SnapshotOf(500, message_bytes);
      snapshot.from_unix_ms = 1'766'000'000'000;
      snapshot.to_unix_ms = 1'766'600'000'000;
      pulse::DropEventsThatDoNotFit(&snapshot, max_bytes);
      snapshot.truncated = true;
      CHECK(!snapshot.events.empty());
      std::vector<std::uint8_t> payload;
      CHECK(ipc::EncodeEnvelope(ReplyWith(std::move(snapshot)), &payload));
      CHECK(payload.size() <= max_bytes);
    }
  }
}

void TestAnswerThatCannotFitBecomesAnError() {
  ipc::TimelineSnapshot snapshot = SnapshotOf(2, kMaxFramePayloadBytes);
  CHECK(pulse::DropEventsThatDoNotFit(&snapshot, kMaxFramePayloadBytes) == 0);
  CHECK(snapshot.events.size() == 2);

  std::vector<std::uint8_t> frame;
  CHECK(!pulse::EncodeReplyFrame(ReplyWith(std::move(snapshot)), &frame));
  const ipc::Envelope reply = Decoded(frame);
  CHECK(reply.request_id == kRequestId);
  const auto& error = std::get<ipc::ErrorResponse>(reply.body);
  CHECK(error.code != 0);
  CHECK(!error.message.empty());
}

void TestPushThatCannotFitSendsNothing() {
  ipc::Envelope push = ReplyWith(SnapshotOf(1, kMaxFramePayloadBytes));
  push.request_id = 0;
  std::vector<std::uint8_t> frame{1, 2, 3};
  CHECK(!pulse::EncodeReplyFrame(push, &frame));
  CHECK(frame.empty());
}

}  // namespace

int main() {
  TestSnapshotThatFitsIsUntouched();
  TestLargeSnapshotKeepsTheNewestEvents();
  TestTheLimitIsNeverExceeded();
  TestAnswerThatCannotFitBecomesAnError();
  TestPushThatCannotFitSendsNothing();
  std::cout << "reply_frame_tests passed\n";
  return 0;
}
