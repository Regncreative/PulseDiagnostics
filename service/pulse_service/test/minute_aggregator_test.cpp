// One record per minute: averages weighted by the time each sample covers,
// spikes kept as maximum, and nothing invented across a pause (ADR-018 A2).

#include "metrics/minute_aggregator.hpp"

#include <cstdint>
#include <cstdlib>
#include <iostream>
#include <string>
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

using pulse::MetricSample;
using pulse::MinuteAggregator;
using pulse::MinuteApp;
using pulse::MinuteRecord;
using pulse::ProcessUsage;
using pulse::Resource;

constexpr std::int64_t kMinuteMs = 60'000;
constexpr std::int64_t kFirstMinute = 29'000'000;
constexpr std::int64_t kStartMs = kFirstMinute * kMinuteMs;
constexpr double kMegabyte = 1024.0 * 1024.0;

std::size_t At(Resource resource) { return static_cast<std::size_t>(resource); }

MetricSample Sample(std::int64_t offset_ms, double cpu) {
  MetricSample sample;
  sample.unix_ms = kStartMs + offset_ms;
  sample.totals[At(Resource::Cpu)] = cpu;
  return sample;
}

ProcessUsage Process(const std::string& name, double cpu, double memory = 0) {
  ProcessUsage process;
  process.name = name;
  process.values[At(Resource::Cpu)] = cpu;
  process.values[At(Resource::Memory)] = memory;
  return process;
}

const MinuteApp* Find(const MinuteRecord& record, const std::string& name,
                      std::int64_t sign_in = pulse::kNoSignIn) {
  for (const MinuteApp& app : record.apps) {
    if (app.executable == name && app.sign_in == sign_in) return &app;
  }
  return nullptr;
}

void AveragesByCoveredTime() {
  MinuteAggregator minutes;
  // Tick 5000 is the baseline; 1 s at 100 %, then 9 s at 0 %.
  CHECK(!minutes.Add(Sample(0, 50), {}, 5'000));
  CHECK(!minutes.Add(Sample(1'000, 100), {}, 6'000));
  CHECK(!minutes.Add(Sample(10'000, 0), {}, 15'000));
  const auto record = minutes.Add(Sample(kMinuteMs, 0), {}, 25'000);
  CHECK(record.has_value());
  CHECK(record->minute_utc == kFirstMinute);
  CHECK(record->totals[At(Resource::Cpu)].average == 100);  // 10.0 %
  CHECK(record->totals[At(Resource::Cpu)].maximum == 1000);
  // Never reported, so missing and not zero.
  CHECK(!record->totals[At(Resource::Gpu)].average.has_value());
}

void PauseIsNotAveraged() {
  MinuteAggregator minutes;
  CHECK(!minutes.Add(Sample(0, 10), {}, 1'000));
  CHECK(!minutes.Add(Sample(1'000, 10), {}, 2'000));
  // Two hours of sleep: the minute before ends, the sample itself is dropped.
  const std::int64_t slept = 2 * 60 * kMinuteMs;
  const auto before = minutes.Add(Sample(slept, 90), {}, 2'000 + slept);
  CHECK(before.has_value());
  CHECK(before->totals[At(Resource::Cpu)].maximum == 100);
  CHECK(!minutes.Finish().has_value());
  // The next one counts again.
  CHECK(!minutes.Add(Sample(slept + 1'000, 20), {}, 3'000 + slept));
  const auto after = minutes.Finish();
  CHECK(after.has_value());
  CHECK(after->minute_utc == kFirstMinute + 120);
  CHECK(after->totals[At(Resource::Cpu)].average == 200);
}

void AddsProcessesOfAnApp() {
  MinuteAggregator minutes;
  MetricSample sample = Sample(0, 30);
  sample.processes = {Process("Render.exe", 10, 100 * kMegabyte),
                      Process("render.exe", 5, 50 * kMegabyte),
                      Process("render.exe", 7, 10 * kMegabyte)};
  const std::vector<std::int64_t> sign_ins = {1, 1, 2};
  CHECK(!minutes.Add(sample, sign_ins, 1'000));
  sample.unix_ms += 10'000;
  CHECK(!minutes.Add(sample, sign_ins, 11'000));
  // The app ends; the minute goes on without it, so its average halves.
  CHECK(!minutes.Add(Sample(20'000, 0), {}, 21'000));
  const auto record = minutes.Finish();
  CHECK(record.has_value());
  CHECK(record->apps.size() == 2);
  const MinuteApp* first = Find(*record, "Render.exe", 1);
  CHECK(first != nullptr);
  CHECK(first->average[At(Resource::Cpu)] == 75);      // 15 % for half the time
  CHECK(first->average[At(Resource::Memory)] == 75);   // MB
  const MinuteApp* second = Find(*record, "render.exe", 2);
  CHECK(second != nullptr);
  CHECK(second->average[At(Resource::Cpu)] == 35);
}

void KeepsTheHeaviestPerResource() {
  MinuteAggregator minutes;
  MetricSample sample = Sample(0, 30);
  for (int i = 0; i < 20; ++i) {
    // CPU falls while memory rises with i, so both ends of the list are kept.
    sample.processes.push_back(Process("app" + std::to_string(i) + ".exe",
                                       20 - i, (i + 1) * kMegabyte));
  }
  sample.processes.push_back(Process("idle.exe", 0.01, 0.1 * kMegabyte));
  CHECK(!minutes.Add(sample, {}, 1'000));
  CHECK(!minutes.Add(sample, {}, 2'000));
  const auto record = minutes.Finish();
  CHECK(record.has_value());
  CHECK(record->apps.size() == 2 * MinuteAggregator::kAppsPerResource);
  CHECK(Find(*record, "app0.exe") != nullptr);
  CHECK(Find(*record, "app7.exe") != nullptr);
  CHECK(Find(*record, "app8.exe") == nullptr);
  CHECK(Find(*record, "app11.exe") == nullptr);
  CHECK(Find(*record, "app12.exe") != nullptr);
  CHECK(Find(*record, "app19.exe") != nullptr);
  CHECK(Find(*record, "idle.exe") == nullptr);
}

void ClockSetBackStartsAnotherMinute() {
  MinuteAggregator minutes;
  CHECK(!minutes.Add(Sample(0, 10), {}, 1'000));
  CHECK(!minutes.Add(Sample(1'000, 10), {}, 2'000));
  const auto record = minutes.Add(Sample(-10 * kMinuteMs, 10), {}, 3'000);
  CHECK(record.has_value());
  CHECK(record->minute_utc == kFirstMinute);
}

}  // namespace

int main() {
  AveragesByCoveredTime();
  PauseIsNotAveraged();
  AddsProcessesOfAnApp();
  KeepsTheHeaviestPerResource();
  ClockSetBackStartsAnotherMinute();
  std::cout << "minute_aggregator_tests passed\n";
  return 0;
}
