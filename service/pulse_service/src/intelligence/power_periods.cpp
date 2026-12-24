#include "intelligence/power_periods.hpp"

#include <optional>

namespace pulse {

std::vector<ipc::PowerPeriod> ToPowerPeriods(
    const std::vector<PowerEvent>& events, std::int64_t from_unix_ms,
    std::int64_t to_unix_ms) {
  std::vector<ipc::PowerPeriod> periods;
  std::optional<ipc::PowerPeriod> open;
  for (const PowerEvent& event : events) {
    switch (event.kind) {
      case PowerEventKind::ShuttingDown:
        // Also when it slept before: it woke up without saying so.
        open = {event.unix_ms, 0, ipc::PowerState::Off};
        break;
      case PowerEventKind::FallingAsleep:
        // Modern Standby can turn into hibernation: still one sleep.
        if (!open) open = {event.unix_ms, 0, ipc::PowerState::Asleep};
        break;
      case PowerEventKind::WokeUp:
      case PowerEventKind::Started:
        if (!open) break;
        open->end_unix_ms = event.unix_ms;
        if (open->end_unix_ms - open->start_unix_ms >= kShortestPowerPeriodMs &&
            open->end_unix_ms > from_unix_ms &&
            open->start_unix_ms < to_unix_ms) {
          periods.push_back(*open);
        }
        open.reset();
        break;
    }
  }
  return periods;
}

}  // namespace pulse
