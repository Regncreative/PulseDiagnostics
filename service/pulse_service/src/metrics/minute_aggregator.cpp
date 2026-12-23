#include "metrics/minute_aggregator.hpp"

#include <algorithm>
#include <cmath>
#include <set>

namespace pulse {
namespace {

constexpr std::int64_t kMillisecondsPerMinute = 60'000;
constexpr double kMillisecondsPerSecond = 1000.0;
constexpr double kStepsPerPercent = 10.0;
constexpr double kBytesPerMegabyte = 1024.0 * 1024.0;

std::string AsciiLower(std::string value) {
  for (char& c : value) {
    if (c >= 'A' && c <= 'Z') c = static_cast<char>(c - 'A' + 'a');
  }
  return value;
}

}  // namespace

std::int64_t ToStoredValue(Resource resource, double value) {
  switch (resource) {
    case Resource::Cpu:
    case Resource::Gpu:
      return std::llround(value * kStepsPerPercent);
    case Resource::Memory:
      return std::llround(value / kBytesPerMegabyte);
    case Resource::Disk:
    case Resource::Network:
      break;
  }
  return std::llround(value);
}

std::optional<MinuteRecord> MinuteAggregator::Add(
    const MetricSample& sample, const std::vector<std::int64_t>& sign_ins,
    std::uint64_t tick_ms) {
  const std::optional<std::uint64_t> last = last_tick_ms_;
  last_tick_ms_ = tick_ms;
  if (!last || tick_ms <= *last || tick_ms - *last > kMaxSampleGapMs) {
    return Finish();
  }

  std::optional<MinuteRecord> finished;
  const std::int64_t minute = sample.unix_ms / kMillisecondsPerMinute;
  if (minute_utc_ && *minute_utc_ != minute) finished = Finish();
  minute_utc_ = minute;

  const double seconds =
      static_cast<double>(tick_ms - *last) / kMillisecondsPerSecond;
  seconds_ += seconds;
  for (std::size_t r = 0; r < kResourceCount; ++r) {
    if (!sample.totals[r]) continue;
    Sum& sum = totals_[r];
    sum.weighted += *sample.totals[r] * seconds;
    sum.seconds += seconds;
    sum.maximum = (std::max)(sum.maximum, *sample.totals[r]);
  }
  for (std::size_t i = 0; i < sample.processes.size(); ++i) {
    const ProcessUsage& process = sample.processes[i];
    if (process.name.empty()) continue;
    const std::int64_t sign_in = i < sign_ins.size() ? sign_ins[i] : kNoSignIn;
    AppSum& app = apps_[{AsciiLower(process.name), sign_in}];
    if (app.executable.empty()) app.executable = process.name;
    for (std::size_t r = 0; r < kResourceCount; ++r) {
      app.weighted[r] += process.values[r].value_or(0) * seconds;
    }
  }
  return finished;
}

std::optional<MinuteRecord> MinuteAggregator::Finish() {
  std::optional<MinuteRecord> record;
  if (minute_utc_ && seconds_ > 0) {
    record.emplace();
    record->minute_utc = *minute_utc_;
    for (std::size_t r = 0; r < kResourceCount; ++r) {
      const Sum& sum = totals_[r];
      if (sum.seconds <= 0) continue;
      const auto resource = static_cast<Resource>(r);
      record->totals[r].average =
          ToStoredValue(resource, sum.weighted / sum.seconds);
      record->totals[r].maximum = ToStoredValue(resource, sum.maximum);
    }

    std::vector<MinuteApp> apps;
    apps.reserve(apps_.size());
    for (const auto& [key, sum] : apps_) {
      MinuteApp app;
      app.executable = sum.executable;
      app.sign_in = key.second;
      for (std::size_t r = 0; r < kResourceCount; ++r) {
        app.average[r] = ToStoredValue(static_cast<Resource>(r),
                                       sum.weighted[r] / seconds_);
      }
      apps.push_back(std::move(app));
    }

    // The heaviest of each resource; an app that rounds to zero is no user.
    std::set<std::size_t> kept;
    std::vector<std::size_t> order(apps.size());
    for (std::size_t r = 0; r < kResourceCount; ++r) {
      for (std::size_t i = 0; i < order.size(); ++i) order[i] = i;
      std::stable_sort(order.begin(), order.end(),
                       [&](std::size_t a, std::size_t b) {
                         return apps[a].average[r] > apps[b].average[r];
                       });
      for (std::size_t i = 0; i < order.size() && i < kAppsPerResource; ++i) {
        if (apps[order[i]].average[r] <= 0) break;
        kept.insert(order[i]);
      }
    }
    for (const std::size_t i : kept) record->apps.push_back(std::move(apps[i]));
  }

  minute_utc_.reset();
  seconds_ = 0;
  totals_ = {};
  apps_.clear();
  return record;
}

void MinuteAggregator::Reset() {
  last_tick_ms_.reset();
  minute_utc_.reset();
  seconds_ = 0;
  totals_ = {};
  apps_.clear();
}

}  // namespace pulse
