#pragma once

#include "collectors/health_metrics_collector.hpp"
#include "metrics/metric_sample.hpp"
#include "pulse_wire.hpp"

#include <condition_variable>
#include <cstdint>
#include <functional>
#include <mutex>
#include <optional>
#include <string>
#include <thread>

namespace pulse {

/// The only caller of the health collector (ADR-018 A1).
///
/// Rates are differences between two readings, so a second caller would
/// shorten them. Live clients, GetHealthSnapshot and the recorder all get the
/// samples taken here: every second while a client shows live values, every
/// ten seconds while only the recorder listens, otherwise none.
class MetricSampler {
 public:
  struct Listeners {
    /// Does a client show live values?
    std::function<bool()> live_wanted;
    std::function<void(const ipc::HealthUpdate&)> on_live;
    /// Is the history recording?
    std::function<bool()> recording_wanted;
    /// Every sample, in order, also those a client asked for.
    std::function<void(const MetricSample&)> on_sample;
  };

  explicit MetricSampler(Listeners listeners);
  ~MetricSampler();
  MetricSampler(const MetricSampler&) = delete;
  MetricSampler& operator=(const MetricSampler&) = delete;

  void Start();
  void Stop();

  /// Looks at once whether live values or recording are wanted. The next live
  /// update carries every process, not only what changed since a sample the
  /// new client never saw.
  void OnLiveClient();
  /// Same, after recording was turned on or off.
  void OnRecordingChanged();

  /// Static facts and the latest sample; takes one if the latest is old.
  [[nodiscard]] ipc::HealthSnapshot Snapshot();
  [[nodiscard]] ipc::HealthStaticInfo StaticInfo();
  [[nodiscard]] ipc::ProcessDetails QueryProcessDetails(std::uint32_t pid);
  [[nodiscard]] bool network_etw_running();
  [[nodiscard]] std::string network_etw_last_error();

 private:
  void Run();
  void Wake();
  /// A sample right after another one would show rates of a few milliseconds
  /// as if they lasted.
  void WaitUntilSampleIsDue();
  /// The next three need `collector_mu_`.
  [[nodiscard]] bool EnsureCollector();
  ipc::HealthUpdate TakeSample();
  [[nodiscard]] std::uint64_t LatestAgeMs() const;

  const Listeners listeners_;

  std::mutex collector_mu_;
  HealthMetricsCollector collector_;
  bool shut_down_ = false;
  std::optional<ipc::HealthSample> latest_;
  std::uint64_t latest_tick_ms_ = 0;

  std::mutex wake_mu_;
  std::condition_variable wake_;
  bool woken_ = false;
  bool stopping_ = false;
  std::thread thread_;
};

/// The part of a health sample that is recorded.
[[nodiscard]] MetricSample ToMetricSample(const ipc::HealthSample& sample,
                                          std::vector<ProcessUsage> processes);

}  // namespace pulse
