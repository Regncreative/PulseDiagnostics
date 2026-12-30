#include "collectors/cpu_load.hpp"

#include <windows.h>

#include <pdh.h>

#include <atomic>
#include <cmath>
#include <cstdint>
#include <cstdlib>
#include <iostream>
#include <numeric>
#include <thread>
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

using namespace pulse;

void TestAveragesAreNoProcessors() {
  // The names and their order as Windows returns them on a PC with twelve
  // logical processors.
  const auto load = LogicalProcessorLoad({
      {L"0,0", 1.0},
      {L"0,1", 2.0},
      {L"0,10", 11.0},
      {L"0,11", 12.0},
      {L"0,2", 3.0},
      {L"0,_Total", 50.0},
      {L"_Total", 50.0},
  });
  CHECK((load == std::vector<double>{1.0, 2.0, 3.0, 11.0, 12.0}));
}

void TestProcessorGroupsFollowEachOther() {
  const auto load = LogicalProcessorLoad({
      {L"1,0", 30.0},
      {L"0,2", 20.0},
      {L"1,_Total", 99.0},
      {L"0,10", 25.0},
  });
  CHECK((load == std::vector<double>{20.0, 25.0, 30.0}));
}

void TestValuesStayPercentages() {
  const auto load = LogicalProcessorLoad({{L"0,0", -0.4}, {L"0,1", 100.2}});
  CHECK((load == std::vector<double>{0.0, 100.0}));
}

void TestOtherNamesAreLeftOut() {
  CHECK(LogicalProcessorLoad({}).empty());
  CHECK(LogicalProcessorLoad({{L"", 1.0}, {L",", 1.0}, {L"0,", 1.0},
                              {L",0", 1.0}, {L"0,1x", 1.0}, {L"7", 1.0}})
            .empty());
}

struct SystemTimes {
  uint64_t idle = 0;
  uint64_t busy_and_idle = 0;
};

SystemTimes ReadSystemTimes() {
  const auto ticks = [](const FILETIME& time) {
    return (static_cast<uint64_t>(time.dwHighDateTime) << 32) |
           time.dwLowDateTime;
  };
  FILETIME idle{}, kernel{}, user{};
  CHECK(GetSystemTimes(&idle, &kernel, &user));
  // The kernel time of GetSystemTimes contains the idle time.
  return {ticks(idle), ticks(kernel) + ticks(user)};
}

/// Under load, "% Processor Utility" and the share of busy time differ by as
/// much as the clock is above the base speed. The load must be the latter.
void TestLoadIsTheShareOfBusyTime() {
  constexpr DWORD kMeasuredMs = 1500;
  constexpr double kTolerance = 5.0;

  PDH_HQUERY query = nullptr;
  CHECK(PdhOpenQueryW(nullptr, 0, &query) == ERROR_SUCCESS);
  CpuLoadCounters counters;
  CHECK(!counters.Total().has_value());
  CHECK(counters.LogicalProcessors().empty());
  counters.AddTo(query);

  const DWORD processors = GetActiveProcessorCount(ALL_PROCESSOR_GROUPS);
  std::atomic<bool> stop = false;
  std::vector<std::thread> workers;
  for (DWORD i = 0; i < (processors + 1) / 2; ++i) {
    workers.emplace_back([&stop] {
      while (!stop.load(std::memory_order_relaxed)) YieldProcessor();
    });
  }
  CHECK(PdhCollectQueryData(query) == ERROR_SUCCESS);
  const SystemTimes before = ReadSystemTimes();
  Sleep(kMeasuredMs);
  CHECK(PdhCollectQueryData(query) == ERROR_SUCCESS);
  const SystemTimes after = ReadSystemTimes();
  stop = true;
  for (auto& worker : workers) worker.join();

  const double all =
      static_cast<double>(after.busy_and_idle - before.busy_and_idle);
  const double busy =
      100.0 * (1.0 - static_cast<double>(after.idle - before.idle) / all);
  const auto total = counters.Total();
  const auto each = counters.LogicalProcessors();
  CHECK(total.has_value());
  const double average =
      std::accumulate(each.begin(), each.end(), 0.0) /
      static_cast<double>(each.empty() ? 1 : each.size());
  std::cout << "busy time " << busy << " %, Pulse " << *total << " %, average of "
            << each.size() << " logical processors " << average << " %\n";
  CHECK(std::fabs(*total - busy) < kTolerance);
  CHECK(each.size() == processors);
  CHECK(std::fabs(average - *total) < kTolerance);

  counters.Clear();
  PdhCloseQuery(query);
  CHECK(!counters.Total().has_value());
}

}  // namespace

int main() {
  TestAveragesAreNoProcessors();
  TestProcessorGroupsFollowEachOther();
  TestValuesStayPercentages();
  TestOtherNamesAreLeftOut();
  TestLoadIsTheShareOfBusyTime();
  std::cout << "cpu_load_tests passed\n";
  return 0;
}
