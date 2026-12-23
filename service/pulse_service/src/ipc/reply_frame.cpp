#include "ipc/reply_frame.hpp"

#include <utility>
#include <variant>

namespace pulse {
namespace {

constexpr std::int32_t kErrorRequestFailed = 3;

bool EncodeFrameOf(const ipc::Envelope& env, std::vector<std::uint8_t>* frame) {
  std::vector<std::uint8_t> payload;
  return ipc::EncodeEnvelope(env, &payload) && ipc::EncodeFrame(payload, frame);
}

std::size_t PayloadBytes(const ipc::Envelope& env) {
  std::vector<std::uint8_t> payload;
  return ipc::EncodeEnvelope(env, &payload) ? payload.size() : 0;
}

}  // namespace

bool EncodeReplyFrame(const ipc::Envelope& env,
                      std::vector<std::uint8_t>* frame) {
  frame->clear();
  if (EncodeFrameOf(env, frame)) return true;
  frame->clear();
  if (env.request_id != 0) {
    ipc::Envelope error;
    error.request_id = env.request_id;
    error.body = ipc::ErrorResponse{
        kErrorRequestFailed, "PulseService could not send its answer",
        "The answer is larger than one message can be", "IpcServer"};
    EncodeFrameOf(error, frame);
  }
  return false;
}

std::size_t DropEventsThatDoNotFit(ipc::TimelineSnapshot* snapshot,
                                   std::size_t max_payload_bytes) {
  std::vector<ipc::TimelineEvent>& events = snapshot->events;

  ipc::Envelope without_events;
  without_events.request_id = UINT64_MAX;  // the longest one can be
  ipc::TimelineSnapshot head;
  head.channel = snapshot->channel;
  head.requested_limit = snapshot->requested_limit;
  head.collected_unix_ms = snapshot->collected_unix_ms;
  head.from_unix_ms = snapshot->from_unix_ms;
  head.to_unix_ms = snapshot->to_unix_ms;
  head.truncated = true;  // the caller may say so afterwards
  without_events.body = std::move(head);
  std::size_t used = PayloadBytes(without_events);

  // Each event is measured in an envelope of its own. That counts a few bytes
  // too many, never too few.
  ipc::Envelope with_one_event;
  with_one_event.body = ipc::TimelineSnapshot{};
  auto& slot = std::get<ipc::TimelineSnapshot>(with_one_event.body).events;
  slot.resize(1);

  std::size_t kept = 0;
  while (kept < events.size()) {
    std::swap(slot.front(), events[kept]);
    const std::size_t bytes = PayloadBytes(with_one_event);
    std::swap(slot.front(), events[kept]);
    if (used + bytes > max_payload_bytes) break;
    used += bytes;
    ++kept;
  }
  if (kept == 0 || kept == events.size()) return 0;

  const std::size_t dropped = events.size() - kept;
  events.resize(kept);
  snapshot->requested_limit = static_cast<std::uint32_t>(kept);
  return dropped;
}

}  // namespace pulse
