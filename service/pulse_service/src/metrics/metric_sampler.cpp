#include "metrics/metric_sampler.hpp"

#include "logging/logger.hpp"

#define WIN32_LEAN_AND_MEAN
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <Windows.h>

#include <chrono>
#include <cstdint>
#include <utility>

namespace pulse {
namespace {

constexpr std::chrono::milliseconds kLiveInterval{1'000};
constexpr std::chrono::milliseconds kRecordingInterval{10'000};
/// While a client shows live values the latest sample is always younger, so
/// a snapshot never takes a sample between two live ones.
constexpr std::uint64_t kSnapshotMaxAgeMs = 2'500;

std::optional<double> Sum(bool has_a, double a, bool has_b, double b) {
  if (!has_a && !has_b) return std::nullopt;
  return (has_a ? a : 0.0) + (has_b ? b : 0.0);
}

}  // namespace

MetricSample ToMetricSample(const ipc::HealthSample& sample,
                            std::vector<ProcessUsage> processes) {
  MetricSample out;
  out.unix_ms = sample.unix_ms;
  const auto set = [&out](Resource resource, std::optional<double> value) {
    out.totals[static_cast<std::size_t>(resource)] = value;
  };
  if (sample.has_cpu_percent) set(Resource::Cpu, sample.cpu_percent);
  if (sample.memory_total_bytes > 0) {
    set(Resource::Memory, static_cast<double>(sample.memory_used_bytes));
  }
  set(Resource::Disk, Sum(sample.has_disk_read_bps, sample.disk_read_bps,
                          sample.has_disk_write_bps, sample.disk_write_bps));
  set(Resource::Network,
      Sum(sample.has_net_download_bps, sample.net_download_bps,
          sample.has_net_upload_bps, sample.net_upload_bps));
  if (sample.has_gpu_percent) set(Resource::Gpu, sample.gpu_percent);
  out.processes = std::move(processes);
  return out;
}

MetricSampler::MetricSampler(Listeners listeners)
    : listeners_(std::move(listeners)) {}

MetricSampler::~MetricSampler() { Stop(); }

void MetricSampler::Start() {
  if (thread_.joinable()) return;
  stopping_ = false;
  thread_ = std::thread([this] { Run(); });
}

void MetricSampler::Stop() {
  if (thread_.joinable()) {
    {
      std::lock_guard lock(wake_mu_);
      stopping_ = true;
    }
    wake_.notify_all();
    thread_.join();
  }
  std::lock_guard lock(collector_mu_);
  shut_down_ = true;
  collector_.Shutdown();
}

void MetricSampler::Wake() {
  {
    std::lock_guard lock(wake_mu_);
    woken_ = true;
  }
  wake_.notify_all();
}

void MetricSampler::OnLiveClient() {
  {
    std::lock_guard lock(collector_mu_);
    collector_.RequestFullInventory();
  }
  Wake();
}

void MetricSampler::OnRecordingChanged() { Wake(); }

bool MetricSampler::EnsureCollector() {
  // Client threads may still ask while the service stops.
  return !shut_down_ && collector_.Initialize();
}

std::uint64_t MetricSampler::LatestAgeMs() const {
  return latest_ ? GetTickCount64() - latest_tick_ms_ : UINT64_MAX;
}

ipc::HealthUpdate MetricSampler::TakeSample() {
  std::vector<ProcessUsage> processes;
  ipc::HealthUpdate update = collector_.CollectHealthUpdate(&processes);
  latest_ = update.sample;
  latest_tick_ms_ = GetTickCount64();
  listeners_.on_sample(ToMetricSample(update.sample, std::move(processes)));
  return update;
}

void MetricSampler::Run() {
  {
    std::lock_guard lock(collector_mu_);
    if (!EnsureCollector()) {
      Logger::Instance().Error("MetricSampler",
                               "Health collector failed to start");
      return;
    }
  }
  for (;;) {
    bool live = listeners_.live_wanted();
    const bool wanted = live || listeners_.recording_wanted();
    if (wanted) {
      WaitUntilSampleIsDue();
      std::optional<ipc::HealthUpdate> update;
      {
        std::lock_guard lock(collector_mu_);
        if (shut_down_) return;
        update = TakeSample();
      }
      live = listeners_.live_wanted();
      if (live) listeners_.on_live(*update);
    }

    std::unique_lock lock(wake_mu_);
    const auto ready = [this] { return woken_ || stopping_; };
    if (wanted) {
      wake_.wait_for(lock, live ? kLiveInterval : kRecordingInterval, ready);
    } else {
      wake_.wait(lock, ready);
    }
    if (stopping_) return;
    woken_ = false;
  }
}

void MetricSampler::WaitUntilSampleIsDue() {
  std::uint64_t age = 0;
  {
    std::lock_guard lock(collector_mu_);
    age = LatestAgeMs();
  }
  const auto due = static_cast<std::uint64_t>(kLiveInterval.count());
  if (age >= due) return;
  std::unique_lock lock(wake_mu_);
  wake_.wait_for(lock, std::chrono::milliseconds(due - age),
                 [this] { return stopping_; });
}

ipc::HealthSnapshot MetricSampler::Snapshot() {
  std::lock_guard lock(collector_mu_);
  ipc::HealthSnapshot snapshot;
  if (!EnsureCollector()) return snapshot;
  snapshot.info = collector_.CollectStatic();
  if (LatestAgeMs() > kSnapshotMaxAgeMs) TakeSample();
  snapshot.sample = *latest_;
  return snapshot;
}

ipc::HealthStaticInfo MetricSampler::StaticInfo() {
  std::lock_guard lock(collector_mu_);
  if (!EnsureCollector()) return {};
  return collector_.CollectStatic();
}

ipc::ProcessDetails MetricSampler::QueryProcessDetails(std::uint32_t pid) {
  std::lock_guard lock(collector_mu_);
  if (!EnsureCollector()) return {};
  return collector_.QueryProcessDetails(pid);
}

bool MetricSampler::network_etw_running() {
  std::lock_guard lock(collector_mu_);
  return collector_.network_etw_running();
}

std::string MetricSampler::network_etw_last_error() {
  std::lock_guard lock(collector_mu_);
  return collector_.network_etw_last_error();
}

}  // namespace pulse
