// The ID of an ended parent can belong to an unrelated process now. Its name
// must not be shown as the parent.

#include "collectors/process_metrics.hpp"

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

int main() {
  using pulse::CouldHaveStarted;
  using pulse::ProcessKey;

  constexpr std::uint64_t kChildStarted = 134'000'000'000'000'000ULL;
  const auto parent_started = [](std::uint64_t time) {
    return ProcessKey{/*pid=*/4242, time};
  };

  CHECK(CouldHaveStarted(parent_started(kChildStarted - 1), kChildStarted));
  CHECK(CouldHaveStarted(parent_started(kChildStarted), kChildStarted));
  CHECK(!CouldHaveStarted(parent_started(kChildStarted + 1), kChildStarted));

  // The System process reports no start time.
  CHECK(CouldHaveStarted(parent_started(0), kChildStarted));
  CHECK(CouldHaveStarted(parent_started(kChildStarted), 0));

  std::cout << "process_metrics_tests passed\n";
  return 0;
}
