#pragma once

#include "pulse_wire.hpp"

#include <cstddef>
#include <cstdint>
#include <vector>

namespace pulse {

/// Encodes [env] into [frame]. Returns false when that is not possible, above
/// all because it is larger than kMaxFramePayloadBytes. A client waits for the
/// answer to its request, so [frame] then holds an error reply for it. It is
/// empty when [env] answers no request.
bool EncodeReplyFrame(const ipc::Envelope& env, std::vector<std::uint8_t>* frame);

/// Drops the oldest events of [snapshot], which lists the newest first, until
/// it fits into [max_payload_bytes]. Returns how many were dropped.
///
/// `requested_limit` becomes the number of events left. The app then knows that
/// the snapshot was cut off there, and does not take it for the whole log. When
/// not even the newest event fits, the snapshot stays as it is.
std::size_t DropEventsThatDoNotFit(ipc::TimelineSnapshot* snapshot,
                                   std::size_t max_payload_bytes);

}  // namespace pulse
