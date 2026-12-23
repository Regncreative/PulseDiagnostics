#pragma once

#include "metrics/metric_sample.hpp"

#include <cstdint>
#include <map>
#include <optional>
#include <string>
#include <utility>
#include <vector>

namespace pulse {

/// Whole numbers as they are stored: CPU and GPU in 0.1 %, memory in MB, disk
/// and network in bytes per second.
using StoredValues = std::array<std::int64_t, kResourceCount>;

[[nodiscard]] std::int64_t ToStoredValue(Resource resource, double value);

/// Sign-in of processes that belong to Windows and services (session 0).
inline constexpr std::int64_t kNoSignIn = 0;

/// Average use of one app in one minute: all processes of one executable in
/// one sign-in added up.
struct MinuteApp {
  std::string executable;
  std::int64_t sign_in = kNoSignIn;
  StoredValues average{};
};

struct MinuteTotal {
  std::optional<std::int64_t> average;
  std::optional<std::int64_t> maximum;
};

struct MinuteRecord {
  std::int64_t minute_utc = 0;  // minutes since 1970
  std::array<MinuteTotal, kResourceCount> totals;
  std::vector<MinuteApp> apps;
};

/// Turns samples into one record per UTC minute (ADR-018 A2).
///
/// Rates in a sample are averages since the sample before, so every sample
/// counts with the time it covers: samples may come every second or every ten.
/// Not thread-safe.
class MinuteAggregator {
 public:
  /// Apps kept per resource.
  static constexpr std::size_t kAppsPerResource = 8;
  /// After a longer pause (sleep, a busy PC) the sample only sets a new
  /// baseline, because its rates would be an average over the pause.
  static constexpr std::uint64_t kMaxSampleGapMs = 30'000;

  /// Adds `sample`, taken at `tick_ms` of a clock that keeps running during
  /// sleep (GetTickCount64). `sign_ins[i]` belongs to `sample.processes[i]`.
  /// Returns the minute before when this sample begins another one.
  [[nodiscard]] std::optional<MinuteRecord> Add(
      const MetricSample& sample, const std::vector<std::int64_t>& sign_ins,
      std::uint64_t tick_ms);

  /// Ends the current minute, for example because recording stops.
  [[nodiscard]] std::optional<MinuteRecord> Finish();

  /// Forgets everything, including the baseline.
  void Reset();

 private:
  struct Sum {
    double weighted = 0;
    double seconds = 0;
    double maximum = 0;
  };
  struct AppSum {
    std::string executable;  // as first seen
    std::array<double, kResourceCount> weighted{};
  };

  std::optional<std::uint64_t> last_tick_ms_;
  std::optional<std::int64_t> minute_utc_;
  double seconds_ = 0;
  std::array<Sum, kResourceCount> totals_{};
  /// By lower-case executable name and sign-in.
  std::map<std::pair<std::string, std::int64_t>, AppSum> apps_;
};

}  // namespace pulse
