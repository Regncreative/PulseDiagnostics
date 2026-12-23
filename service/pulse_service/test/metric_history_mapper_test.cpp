// Requests for the metric history are checked before they reach the file, and
// answers keep "not reported" apart from zero (ADR-018 A6).

#include "ipc/metric_history_mapper.hpp"

#include <cstdint>
#include <cstdlib>
#include <iostream>
#include <string>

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
  using namespace pulse;
  HistoryRequest request;
  std::string error;

  // 10:00:00 to 11:00:00 covers the minutes 10:00 to 10:59.
  constexpr std::int64_t kTen = 29'000'000;
  ipc::GetMetricHistory hour{kTen * kMillisecondsPerMinute,
                             (kTen + 60) * kMillisecondsPerMinute, 30, false};
  CHECK(ToHistoryRequest(hour, &request, &error));
  CHECK(request.from_minute == kTen);
  CHECK(request.to_minute == kTen + 59);
  CHECK(request.max_points == 30);

  for (const ipc::GetMetricHistory& bad :
       {ipc::GetMetricHistory{5, 5, 10, false},
        ipc::GetMetricHistory{10, 5, 10, false},
        ipc::GetMetricHistory{INT64_MIN, INT64_MAX, 10, false},
        ipc::GetMetricHistory{0, INT64_MAX, 10, false},
        ipc::GetMetricHistory{0, 60'000, 0, false},
        ipc::GetMetricHistory{0, 60'000, UINT32_MAX, false}}) {
    error.clear();
    CHECK(!ToHistoryRequest(bad, &request, &error));
    CHECK(!error.empty());
  }

  HistoryRange range;
  range.minutes_per_point = 2;
  HistoryPoint point;
  point.minute_utc = kTen;
  point.totals[static_cast<std::size_t>(Resource::Cpu)] = {0, 750};
  range.points.push_back(point);
  HistoryExtent extent;
  extent.oldest_minute_utc = kTen - 100;
  extent.highest_network = 9;
  const ipc::MetricHistory history = ToMetricHistory(hour, range, extent);
  CHECK(history.minutes_per_point == 2);
  CHECK(history.points.size() == 1);
  CHECK(history.points[0].start_unix_ms == hour.from_unix_ms);
  CHECK(history.points[0].cpu == std::uint64_t{0});
  CHECK(history.points[0].cpu_max == std::uint64_t{750});
  CHECK(!history.points[0].gpu.has_value());
  CHECK(history.oldest_unix_ms == (kTen - 100) * kMillisecondsPerMinute);
  CHECK(history.highest_network == 9);
  CHECK(ToMetricHistory(hour, {}, {}).oldest_unix_ms == 0);

  AppsOfMinute minute;
  minute.recorded = true;
  minute.apps.push_back({"game.exe", 3, {310, 6200, 8, 9, 870}});
  ipc::MinuteApps apps = ToMinuteApps(kTen, minute);
  CHECK(apps.minute_unix_ms == hour.from_unix_ms);
  CHECK(apps.recorded);
  CHECK(apps.apps.size() == 1);
  CHECK(apps.apps[0].executable == "game.exe");
  CHECK(apps.apps[0].memory == 6200);
  CHECK(apps.apps[0].gpu == 870);
  CHECK(!apps.other_users.has_value());
  minute.has_other_users = true;
  minute.other_users = {40, 900, 0, 0, 0};
  apps = ToMinuteApps(kTen, minute);
  CHECK(apps.other_users.has_value());
  CHECK(apps.other_users->executable.empty());
  CHECK(apps.other_users->memory == 900);

  std::cout << "metric_history_mapper_tests passed\n";
  return 0;
}
