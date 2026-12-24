#pragma once

#include "pulse_wire.hpp"

#include <cstdint>
#include <vector>

namespace pulse {

/// Reads from the System log when the PC was off or asleep (ADR-018 B4).
class PowerHistoryCollector {
 public:
  /// A period is found if it began at most this long before the range.
  static constexpr std::int64_t kLookBackDays = 31;
  /// Newest events read; Modern Standby can log hundreds a day.
  static constexpr std::size_t kMaxEvents = 5000;

  /// Empty when the log cannot be read or Windows logged nothing.
  [[nodiscard]] std::vector<ipc::PowerPeriod> Collect(
      std::int64_t from_unix_ms, std::int64_t to_unix_ms) const;
};

}  // namespace pulse
