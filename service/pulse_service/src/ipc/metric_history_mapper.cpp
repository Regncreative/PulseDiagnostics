#include "ipc/metric_history_mapper.hpp"

#include <algorithm>
#include <optional>

namespace pulse {
namespace {

constexpr std::uint32_t kMaxPoints = 7 * 24 * 60;  // a week of minutes
constexpr std::int64_t kMaxRangeMs = 31LL * 24 * 60 * kMillisecondsPerMinute;

/// Usage is never negative; a value that is one would be a damaged row.
std::uint64_t ToWire(std::int64_t value) {
  return static_cast<std::uint64_t>((std::max)(value, std::int64_t{0}));
}

std::optional<std::uint64_t> ToWire(const std::optional<std::int64_t>& value) {
  if (!value) return std::nullopt;
  return ToWire(*value);
}

const MinuteTotal& Of(const HistoryPoint& point, Resource resource) {
  return point.totals[static_cast<std::size_t>(resource)];
}

ipc::MinuteAppUsage ToUsage(const std::string& executable,
                            const StoredValues& values) {
  const auto value = [&values](Resource resource) {
    return ToWire(values[static_cast<std::size_t>(resource)]);
  };
  return {executable,           value(Resource::Cpu),  value(Resource::Memory),
          value(Resource::Disk), value(Resource::Network), value(Resource::Gpu)};
}

}  // namespace

bool ToHistoryRequest(const ipc::GetMetricHistory& message,
                      HistoryRequest* request, std::string* error) {
  if (message.from_unix_ms < 0 || message.to_unix_ms <= message.from_unix_ms ||
      message.to_unix_ms - message.from_unix_ms > kMaxRangeMs) {
    *error = "The time range is empty or longer than 31 days";
    return false;
  }
  if (message.max_points == 0 || message.max_points > kMaxPoints) {
    *error = "max_points must be 1 to " + std::to_string(kMaxPoints);
    return false;
  }
  request->from_minute = message.from_unix_ms / kMillisecondsPerMinute;
  request->to_minute = (message.to_unix_ms - 1) / kMillisecondsPerMinute;
  request->max_points = message.max_points;
  return true;
}

ipc::MetricHistory ToMetricHistory(const ipc::GetMetricHistory& message,
                                   const HistoryRange& range,
                                   const HistoryExtent& extent) {
  ipc::MetricHistory out;
  out.from_unix_ms = message.from_unix_ms;
  out.to_unix_ms = message.to_unix_ms;
  out.minutes_per_point = range.minutes_per_point;
  out.points.reserve(range.points.size());
  for (const HistoryPoint& point : range.points) {
    ipc::MetricPoint& to = out.points.emplace_back();
    to.start_unix_ms = point.minute_utc * kMillisecondsPerMinute;
    to.cpu = ToWire(Of(point, Resource::Cpu).average);
    to.cpu_max = ToWire(Of(point, Resource::Cpu).maximum);
    to.memory = ToWire(Of(point, Resource::Memory).average);
    to.memory_max = ToWire(Of(point, Resource::Memory).maximum);
    to.disk = ToWire(Of(point, Resource::Disk).average);
    to.disk_max = ToWire(Of(point, Resource::Disk).maximum);
    to.network = ToWire(Of(point, Resource::Network).average);
    to.network_max = ToWire(Of(point, Resource::Network).maximum);
    to.gpu = ToWire(Of(point, Resource::Gpu).average);
    to.gpu_max = ToWire(Of(point, Resource::Gpu).maximum);
  }
  if (extent.oldest_minute_utc) {
    out.oldest_unix_ms = *extent.oldest_minute_utc * kMillisecondsPerMinute;
  }
  out.highest_disk = ToWire(extent.highest_disk);
  out.highest_network = ToWire(extent.highest_network);
  return out;
}

ipc::MinuteApps ToMinuteApps(std::int64_t minute_utc,
                             const AppsOfMinute& apps) {
  ipc::MinuteApps out;
  out.minute_unix_ms = minute_utc * kMillisecondsPerMinute;
  out.recorded = apps.recorded;
  out.apps.reserve(apps.apps.size());
  for (const MinuteApp& app : apps.apps) {
    out.apps.push_back(ToUsage(app.executable, app.average));
  }
  if (apps.has_other_users) out.other_users = ToUsage({}, apps.other_users);
  return out;
}

}  // namespace pulse
