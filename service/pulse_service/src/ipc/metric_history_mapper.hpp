#pragma once

#include "pulse_wire.hpp"
#include "storage/metric_history_store.hpp"

#include <cstdint>
#include <string>

namespace pulse {

inline constexpr std::int64_t kMillisecondsPerMinute = 60'000;

/// Minutes and points a GetMetricHistory request asks for.
struct HistoryRequest {
  std::int64_t from_minute = 0;  // both included
  std::int64_t to_minute = 0;
  std::uint32_t max_points = 0;
};

/// False with the reason in `error` for a range that makes no sense.
[[nodiscard]] bool ToHistoryRequest(const ipc::GetMetricHistory& message,
                                    HistoryRequest* request,
                                    std::string* error);

/// The recorded part of the answer; power periods are added by the caller.
[[nodiscard]] ipc::MetricHistory ToMetricHistory(
    const ipc::GetMetricHistory& message, const HistoryRange& range,
    const HistoryExtent& extent);

[[nodiscard]] ipc::MinuteApps ToMinuteApps(std::int64_t minute_utc,
                                           const AppsOfMinute& apps);

}  // namespace pulse
