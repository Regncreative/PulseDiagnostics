// When the PC was off or asleep, from the events Windows logs about it.

#include "intelligence/power_periods.hpp"

#include <cstdint>
#include <cstdlib>
#include <iostream>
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

using pulse::PowerEvent;
using pulse::PowerEventKind;
using pulse::ToPowerPeriods;
using pulse::ipc::PowerState;

constexpr std::int64_t kHour = 60 * 60 * 1000;
constexpr std::int64_t kSecond = 1000;

PowerEvent At(std::int64_t unix_ms, PowerEventKind kind) {
  return {unix_ms, kind};
}

}  // namespace

int main() {
  using enum PowerEventKind;

  // A night off, and an afternoon asleep.
  auto periods = ToPowerPeriods(
      {At(10 * kHour, ShuttingDown), At(18 * kHour, Started),
       At(24 * kHour, FallingAsleep), At(26 * kHour, WokeUp)},
      0, 30 * kHour);
  CHECK(periods.size() == 2);
  CHECK(periods[0].state == PowerState::Off);
  CHECK(periods[0].start_unix_ms == 10 * kHour);
  CHECK(periods[0].end_unix_ms == 18 * kHour);
  CHECK(periods[1].state == PowerState::Asleep);
  CHECK(periods[1].end_unix_ms == 26 * kHour);

  // A power cut: Windows starts without having shut down.
  CHECK(ToPowerPeriods({At(5 * kHour, Started)}, 0, 30 * kHour).empty());

  // Power lost while asleep: it was off or asleep until it started.
  periods = ToPowerPeriods({At(1 * kHour, FallingAsleep), At(9 * kHour, Started)},
                           0, 30 * kHour);
  CHECK(periods.size() == 1);
  CHECK(periods[0].state == PowerState::Asleep);
  CHECK(periods[0].end_unix_ms == 9 * kHour);

  // Modern Standby that turns into hibernation is one sleep.
  periods = ToPowerPeriods(
      {At(1 * kHour, FallingAsleep), At(2 * kHour, FallingAsleep),
       At(9 * kHour, WokeUp), At(9 * kHour + kSecond, WokeUp)},
      0, 30 * kHour);
  CHECK(periods.size() == 1);
  CHECK(periods[0].start_unix_ms == 1 * kHour);

  // Only what touches the range, and nothing shorter than a point.
  const std::vector<PowerEvent> events = {
      At(1 * kHour, ShuttingDown), At(2 * kHour, Started),
      At(3 * kHour, FallingAsleep), At(3 * kHour + 5 * kSecond, WokeUp),
      At(4 * kHour, ShuttingDown), At(8 * kHour, Started),
      At(20 * kHour, ShuttingDown), At(21 * kHour, Started)};
  periods = ToPowerPeriods(events, 2 * kHour, 6 * kHour);
  CHECK(periods.size() == 1);
  CHECK(periods[0].start_unix_ms == 4 * kHour);
  CHECK(periods[0].end_unix_ms == 8 * kHour);

  // Still going on, as far as the log knows: nothing is claimed.
  CHECK(ToPowerPeriods({At(1 * kHour, FallingAsleep)}, 0, 30 * kHour).empty());

  std::cout << "power_periods_tests passed\n";
  return 0;
}
