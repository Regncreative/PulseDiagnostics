#include "collectors/power_history_collector.hpp"

#include "collectors/event_log_collector.hpp"
#include "intelligence/power_periods.hpp"
#include "logging/logger.hpp"
#include "windows/wevt_helpers.hpp"

#include <algorithm>
#include <optional>
#include <string>

namespace pulse {
namespace {

constexpr std::int64_t kMillisecondsPerDay = 24LL * 60 * 60 * 1000;
constexpr DWORD kQueryBatchSize = 64;
constexpr char kKernelGeneral[] = "Microsoft-Windows-Kernel-General";
constexpr char kKernelPower[] = "Microsoft-Windows-Kernel-Power";

// Providers, IDs and their meaning as in the messages Windows registers for
// them (Get-WinEvent -ListProvider).
std::wstring Query(std::int64_t from_unix_ms) {
  return L"*[System[" + wevt::TimeCondition(from_unix_ms, 0) +
         L" and ("
         L"(Provider[@Name='Microsoft-Windows-Kernel-General'] and "
         L"(EventID=12 or EventID=13)) or "
         L"(Provider[@Name='Microsoft-Windows-Kernel-Power'] and "
         L"(EventID=42 or EventID=107 or EventID=506 or EventID=507)))]]";
}

std::optional<PowerEventKind> KindOf(const EventRecord& record) {
  const std::uint32_t id = record.event_id.value_or(0);
  if (record.provider_name == kKernelGeneral) {
    if (id == 12) return PowerEventKind::Started;
    if (id == 13) return PowerEventKind::ShuttingDown;
  } else if (record.provider_name == kKernelPower) {
    if (id == 42 || id == 506) return PowerEventKind::FallingAsleep;
    if (id == 107 || id == 507) return PowerEventKind::WokeUp;
  }
  return std::nullopt;
}

}  // namespace

std::vector<ipc::PowerPeriod> PowerHistoryCollector::Collect(
    std::int64_t from_unix_ms, std::int64_t to_unix_ms) const {
  DWORD error = ERROR_SUCCESS;
  const wevt::EvtHandle query = wevt::QueryChannel(
      L"System", /*reverse_direction=*/true, &error,
      Query(from_unix_ms - kLookBackDays * kMillisecondsPerDay));
  if (!query) {
    Logger::Instance().Warn(
        "PowerHistory", "EvtQuery failed: " + wevt::FormatWin32Error(error));
    return {};
  }
  const wevt::EvtHandle context = wevt::CreateSystemRenderContext(&error);
  if (!context) {
    Logger::Instance().Warn("PowerHistory",
                            "EvtCreateRenderContext failed: " +
                                wevt::FormatWin32Error(error));
    return {};
  }

  std::vector<PowerEvent> events;
  while (events.size() < kMaxEvents) {
    const std::vector<wevt::EvtHandle> batch =
        wevt::NextEvents(query.get(), kQueryBatchSize, &error);
    if (batch.empty()) break;
    for (const wevt::EvtHandle& handle : batch) {
      const auto record = EventLogCollector::ParseEvtHandle(
          handle.get(), context.get(), /*format_message=*/false);
      if (!record || !record->timestamp_unix_ms) continue;
      if (const auto kind = KindOf(*record)) {
        events.push_back({*record->timestamp_unix_ms, *kind});
      }
    }
  }
  std::reverse(events.begin(), events.end());
  return ToPowerPeriods(events, from_unix_ms, to_unix_ms);
}

}  // namespace pulse
