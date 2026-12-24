#pragma once

#include "pulse_wire.hpp"

#include <cstdint>
#include <vector>

namespace pulse {

/// What an event of the System log says about the power state of the PC.
enum class PowerEventKind {
  ShuttingDown,  // Kernel-General 13 "The operating system is shutting down"
  Started,       // Kernel-General 12 "The operating system started"
  FallingAsleep, // Kernel-Power 42 "entering sleep", 506 "Modern Standby"
  WokeUp,        // Kernel-Power 107 "resumed from sleep", 507
};

struct PowerEvent {
  std::int64_t unix_ms = 0;
  PowerEventKind kind = PowerEventKind::Started;
};

/// Shorter times are left out: one point of a chart covers a minute, and
/// Modern Standby can come and go every few seconds.
inline constexpr std::int64_t kShortestPowerPeriodMs = 60'000;

/// The times in which the PC was off or asleep, as far as they touch
/// `from_unix_ms` to `to_unix_ms`. `events` are ordered oldest first.
///
/// A start without a shutdown before it (power cut, crash) proves nothing
/// about when the PC stopped, so it gives no period. A shutdown with fast
/// startup is logged as sleep, so *asleep* can also mean *shut down*; Windows
/// does not document how to tell them apart.
[[nodiscard]] std::vector<ipc::PowerPeriod> ToPowerPeriods(
    const std::vector<PowerEvent>& events, std::int64_t from_unix_ms,
    std::int64_t to_unix_ms);

}  // namespace pulse
