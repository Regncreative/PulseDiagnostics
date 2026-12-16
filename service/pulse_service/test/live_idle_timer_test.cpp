#include "ipc/live_idle_timer.hpp"

#include <cstdint>
#include <cstdlib>
#include <iostream>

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

constexpr uint64_t kDelayMs = 60'000;
constexpr bool kWantsLive = true;
constexpr bool kNobodyWantsLive = false;
constexpr bool kSubscribed = true;
constexpr bool kNotSubscribed = false;

void StopsOnlyAfterTheDelay() {
  pulse::LiveIdleTimer timer(kDelayMs);
  CHECK(!timer.ShouldStop(kNobodyWantsLive, kSubscribed, 1'000));   // idle starts
  CHECK(!timer.ShouldStop(kNobodyWantsLive, kSubscribed, 30'000));
  CHECK(!timer.ShouldStop(kNobodyWantsLive, kSubscribed, 60'999));
  CHECK(timer.ShouldStop(kNobodyWantsLive, kSubscribed, 61'000));
}

void AClientTurningLiveOnRestartsTheWait() {
  // The user leaves the Timeline page and comes back within the delay.
  pulse::LiveIdleTimer timer(kDelayMs);
  CHECK(!timer.ShouldStop(kNobodyWantsLive, kSubscribed, 0));
  CHECK(!timer.ShouldStop(kWantsLive, kSubscribed, 50'000));
  CHECK(!timer.ShouldStop(kNobodyWantsLive, kSubscribed, 55'000));  // new idle
  CHECK(!timer.ShouldStop(kNobodyWantsLive, kSubscribed, 100'000));
  CHECK(timer.ShouldStop(kNobodyWantsLive, kSubscribed, 115'000));
}

void ABriefClientBetweenTwoChecksRestartsTheWait() {
  // The checks run once a second; a client can turn live on and off in
  // between. Found with a test client that stayed connected for ~100 ms.
  pulse::LiveIdleTimer timer(kDelayMs);
  CHECK(!timer.ShouldStop(kNobodyWantsLive, kSubscribed, 0));
  timer.Reset();  // client turned live on at 50 s, gone before the next check
  CHECK(!timer.ShouldStop(kNobodyWantsLive, kSubscribed, 50'500));  // new idle
  CHECK(!timer.ShouldStop(kNobodyWantsLive, kSubscribed, 61'000));
  CHECK(!timer.ShouldStop(kNobodyWantsLive, kSubscribed, 110'000));
  CHECK(timer.ShouldStop(kNobodyWantsLive, kSubscribed, 110'500));
}

void FiresOncePerIdlePeriod() {
  pulse::LiveIdleTimer timer(kDelayMs);
  CHECK(!timer.ShouldStop(kNobodyWantsLive, kSubscribed, 0));
  CHECK(timer.ShouldStop(kNobodyWantsLive, kSubscribed, kDelayMs));
  // Subscriptions are closed now; nothing more to stop.
  CHECK(!timer.ShouldStop(kNobodyWantsLive, kNotSubscribed, kDelayMs + 1'000));
  CHECK(!timer.ShouldStop(kNobodyWantsLive, kNotSubscribed, 10 * kDelayMs));
}

void NothingToStopBeforeTheFirstSubscription() {
  pulse::LiveIdleTimer timer(kDelayMs);
  CHECK(!timer.ShouldStop(kNobodyWantsLive, kNotSubscribed, 0));
  CHECK(!timer.ShouldStop(kNobodyWantsLive, kNotSubscribed, 10 * kDelayMs));
  // Subscribed later (a client turned live on, then off): a full wait again.
  CHECK(!timer.ShouldStop(kNobodyWantsLive, kSubscribed, 11 * kDelayMs));
  CHECK(!timer.ShouldStop(kNobodyWantsLive, kSubscribed, 11 * kDelayMs + 1));
  CHECK(timer.ShouldStop(kNobodyWantsLive, kSubscribed, 12 * kDelayMs));
}

}  // namespace

int main() {
  StopsOnlyAfterTheDelay();
  AClientTurningLiveOnRestartsTheWait();
  ABriefClientBetweenTwoChecksRestartsTheWait();
  FiresOncePerIdlePeriod();
  NothingToStopBeforeTheFirstSubscription();
  std::cout << "live_idle_timer_tests passed\n";
  return 0;
}
