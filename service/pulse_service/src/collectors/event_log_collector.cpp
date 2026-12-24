#include "collectors/event_log_collector.hpp"

#include "intelligence/crash_explainer.hpp"
#include "intelligence/wake_explainer.hpp"
#include "logging/logger.hpp"
#include "windows/wevt_helpers.hpp"

#include <algorithm>
#include <iostream>
#include <optional>
#include <utility>

#define WIN32_LEAN_AND_MEAN
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <Windows.h>
#include <winevt.h>

namespace pulse {
namespace {

EventLevel LevelFromVariant(const EVT_VARIANT& variant) {
  if (variant.Type == EvtVarTypeNull) {
    return EventLevel::Unknown;
  }
  if (variant.Type == EvtVarTypeByte) {
    switch (variant.ByteVal) {
      case 0:
        return EventLevel::LogAlways;
      case 1:
        return EventLevel::Critical;
      case 2:
        return EventLevel::Error;
      case 3:
        return EventLevel::Warning;
      case 4:
        return EventLevel::Information;
      case 5:
        return EventLevel::Verbose;
      default:
        return EventLevel::Unknown;
    }
  }
  return EventLevel::Unknown;
}

EventRecord ParseSystemProperties(const EVT_VARIANT* properties,
                                  DWORD property_count,
                                  EVT_HANDLE event_handle,
                                  bool format_message,
                                  EventOrigin origin) {
  EventRecord record;
  std::optional<FILETIME> created_at;

  auto at = [&](EVT_SYSTEM_PROPERTY_ID id) -> const EVT_VARIANT* {
    const auto index = static_cast<DWORD>(id);
    if (index >= property_count) {
      return nullptr;
    }
    return &properties[index];
  };

  std::wstring provider_wide;
  if (const EVT_VARIANT* provider = at(EvtSystemProviderName)) {
    record.provider_name = wevt::VariantToUtf8String(*provider);
    if (provider->Type == EvtVarTypeString && provider->StringVal != nullptr) {
      provider_wide = provider->StringVal;
    }
  }

  if (const EVT_VARIANT* id = at(EvtSystemEventID)) {
    if (id->Type == EvtVarTypeUInt16) {
      record.event_id = id->UInt16Val;
    }
  }

  if (const EVT_VARIANT* level = at(EvtSystemLevel)) {
    record.level = LevelFromVariant(*level);
  }

  if (const EVT_VARIANT* created = at(EvtSystemTimeCreated)) {
    if (created->Type == EvtVarTypeFileTime) {
      FILETIME ft{};
      ft.dwLowDateTime =
          static_cast<DWORD>(created->FileTimeVal & 0xFFFFFFFFull);
      ft.dwHighDateTime =
          static_cast<DWORD>((created->FileTimeVal >> 32) & 0xFFFFFFFFull);
      created_at = ft;
      const std::string iso = wevt::FileTimeToIso8601Utc(ft);
      if (!iso.empty()) {
        record.timestamp_utc = iso;
      }
      const auto unix_ms = wevt::FileTimeToUnixMs(ft);
      if (unix_ms > 0) {
        record.timestamp_unix_ms = unix_ms;
      }
    }
  }

  if (const EVT_VARIANT* channel = at(EvtSystemChannel)) {
    record.channel = wevt::VariantToUtf8String(*channel);
  }

  if (const EVT_VARIANT* computer = at(EvtSystemComputer)) {
    record.computer_name = wevt::VariantToUtf8String(*computer);
  }

  if (const EVT_VARIANT* record_id = at(EvtSystemEventRecordId)) {
    if (record_id->Type == EvtVarTypeUInt64) {
      record.record_id = record_id->UInt64Val;
    }
  }

  if (const EVT_VARIANT* task = at(EvtSystemTask)) {
    if (task->Type == EvtVarTypeUInt16) {
      record.task = task->UInt16Val;
    } else if (task->Type == EvtVarTypeByte) {
      record.task = task->ByteVal;
    } else if (task->Type == EvtVarTypeUInt32) {
      record.task = static_cast<std::uint16_t>(task->UInt32Val);
    }
  }

  if (const EVT_VARIANT* opcode = at(EvtSystemOpcode)) {
    if (opcode->Type == EvtVarTypeByte) {
      record.opcode = opcode->ByteVal;
    } else if (opcode->Type == EvtVarTypeUInt16) {
      record.opcode = static_cast<std::uint8_t>(opcode->UInt16Val);
    }
  }

  if (const EVT_VARIANT* keywords = at(EvtSystemKeywords)) {
    if (keywords->Type == EvtVarTypeUInt64 ||
        keywords->Type == EvtVarTypeHexInt64) {
      record.keywords = keywords->UInt64Val;
    }
  }

  if (const EVT_VARIANT* process_id = at(EvtSystemProcessID)) {
    if (process_id->Type == EvtVarTypeUInt32) {
      record.process_id = process_id->UInt32Val;
    }
  }

  if (const EVT_VARIANT* thread_id = at(EvtSystemThreadID)) {
    if (thread_id->Type == EvtVarTypeUInt32) {
      record.thread_id = thread_id->UInt32Val;
    }
  }

  if (const EVT_VARIANT* user = at(EvtSystemUserID)) {
    if (user->Type == EvtVarTypeSid && user->SidVal != nullptr) {
      record.user_sid = wevt::SidToString(user->SidVal);
    }
  }

  if (const EVT_VARIANT* activity = at(EvtSystemActivityID)) {
    if (activity->Type == EvtVarTypeGuid && activity->GuidVal != nullptr) {
      record.activity_id = wevt::GuidToString(activity->GuidVal);
    }
  }

  if (const EVT_VARIANT* related = at(EvtSystemRelatedActivityID)) {
    if (related->Type == EvtVarTypeGuid && related->GuidVal != nullptr) {
      record.related_activity_id = wevt::GuidToString(related->GuidVal);
    }
  }

  if (!format_message) {
    return record;
  }

  // Best-effort message — missing publisher metadata is common and non-fatal.
  if (!provider_wide.empty()) {
    record.message = wevt::FormatEventMessage(event_handle, provider_wide);
  }

  if (origin == EventOrigin::ThisPc && created_at.has_value() &&
      record.process_id.has_value() && *record.process_id != 0) {
    record.process_name =
        wevt::TryProcessImageNameAt(*record.process_id, *created_at);
  }

  return record;
}

/// Crash and wake events are explained from their EventData (stop code,
/// power button, wake source). They are rare, so rendering their XML up front
/// is cheap.
void AttachDiagnosticXml(EVT_HANDLE event_handle, EventRecord* record) {
  if (record->event_id.has_value() &&
      (IsCrashDiagnosticEvent(record->provider_name, *record->event_id) ||
       IsWakeDiagnosticEvent(record->provider_name, *record->event_id))) {
    record->raw_xml = wevt::RenderEventXml(event_handle);
  }
}

/// XPath for `range`. Levels: 1 critical, 2 error, 3 warning.
std::wstring RangeQuery(const EventRange& range) {
  std::wstring conditions;
  if (range.from_unix_ms != 0 || range.to_unix_ms != 0) {
    conditions = wevt::TimeCondition(range.from_unix_ms, range.to_unix_ms);
  }
  if (range.problems_only) {
    if (!conditions.empty()) conditions += L" and ";
    conditions += L"(Level=1 or Level=2 or Level=3)";
  }
  return conditions.empty() ? L"*" : L"*[System[" + conditions + L"]]";
}

/// Newest first, with the record number to break ties.
bool IsNewer(const EventRecord& a, const EventRecord& b) {
  const auto a_time = a.timestamp_unix_ms.value_or(0);
  const auto b_time = b.timestamp_unix_ms.value_or(0);
  if (a_time != b_time) return a_time > b_time;
  return a.record_id.value_or(0) > b.record_id.value_or(0);
}

const char* OrUnavailable(const std::string& value) {
  return value.empty() ? "(unavailable)" : value.c_str();
}

}  // namespace

CollectResult<std::vector<EventRecord>> EventLogCollector::CollectLatest(
    const std::wstring& channel,
    std::size_t limit) const {
  if (channel.empty()) {
    return CollectResult<std::vector<EventRecord>>::Failure(
        "Channel name is empty");
  }
  if (limit == 0) {
    return CollectResult<std::vector<EventRecord>>::Success({});
  }

  DWORD error = ERROR_SUCCESS;
  wevt::EvtHandle query =
      wevt::QueryChannel(channel, /*reverse_direction=*/true, &error);
  if (!query) {
    return CollectResult<std::vector<EventRecord>>::Failure(
        "EvtQuery failed for channel '" + wevt::WideToUtf8(channel) + "': " +
        wevt::FormatWin32Error(error));
  }

  wevt::EvtHandle context = wevt::CreateSystemRenderContext(&error);
  if (!context) {
    return CollectResult<std::vector<EventRecord>>::Failure(
        "EvtCreateRenderContext failed: " + wevt::FormatWin32Error(error));
  }

  std::vector<EventRecord> events;
  events.reserve(limit);

  // EvtQueryReverseDirection yields newest-first; collect until `limit`.
  while (events.size() < limit) {
    const DWORD batch_size = static_cast<DWORD>(
        std::min<std::size_t>(64, limit - events.size()));
    error = ERROR_SUCCESS;
    std::vector<wevt::EvtHandle> batch =
        wevt::NextEvents(query.get(), batch_size, &error);

    if (batch.empty()) {
      if (error == ERROR_NO_MORE_ITEMS || error == ERROR_TIMEOUT ||
          error == ERROR_SUCCESS) {
        break;
      }
      if (!events.empty()) {
        Logger::Instance().Warn(
            "EventLogCollector",
            "EvtNext ended early: " + wevt::FormatWin32Error(error));
        break;
      }
      return CollectResult<std::vector<EventRecord>>::Failure(
          "EvtNext failed: " + wevt::FormatWin32Error(error));
    }

    for (wevt::EvtHandle& event_handle : batch) {
      if (events.size() >= limit) {
        break;
      }

      std::vector<BYTE> buffer;
      DWORD render_error = ERROR_SUCCESS;
      DWORD property_count = 0;
      if (!wevt::RenderSystemValues(context.get(), event_handle.get(), &buffer,
                                    &property_count, &render_error)) {
        Logger::Instance().Warn(
            "EventLogCollector",
            "Skipping event — render failed: " +
                wevt::FormatWin32Error(render_error));
        continue;
      }

      if (property_count == 0 || buffer.size() < sizeof(EVT_VARIANT)) {
        Logger::Instance().Warn("EventLogCollector",
                                "Skipping event — empty render buffer");
        continue;
      }

      const auto* properties =
          reinterpret_cast<const EVT_VARIANT*>(buffer.data());

      try {
        EventRecord record = ParseSystemProperties(
            properties, property_count, event_handle.get(),
            /*format_message=*/true, EventOrigin::ThisPc);
        AttachDiagnosticXml(event_handle.get(), &record);
        events.push_back(std::move(record));
      } catch (...) {
        Logger::Instance().Warn("EventLogCollector",
                                "Skipping event — unexpected parse failure");
      }
    }
  }

  Logger::Instance().Info(
      "EventLogCollector",
      "Collected " + std::to_string(events.size()) + " events from " +
          wevt::WideToUtf8(channel));

  return CollectResult<std::vector<EventRecord>>::Success(std::move(events));
}

CollectResult<std::vector<EventRecord>> EventLogCollector::CollectLatestMulti(
    const std::vector<std::wstring>& channels,
    std::size_t limit) const {
  if (limit == 0) {
    return CollectResult<std::vector<EventRecord>>::Success({});
  }
  if (channels.empty()) {
    return CollectResult<std::vector<EventRecord>>::Failure(
        "No Event Log channels requested");
  }

  // Fair share so Application/WU cannot drown System (and vice versa).
  // Over-collect slightly per channel, then trim after merge.
  const std::size_t per_channel =
      std::max<std::size_t>(16, (limit + channels.size() - 1) / channels.size());

  std::vector<EventRecord> merged;
  merged.reserve(std::min(limit * 2, per_channel * channels.size()));
  std::vector<std::string> failures;
  std::size_t ok_channels = 0;

  for (const std::wstring& channel : channels) {
    auto collected = CollectLatest(channel, per_channel);
    if (!collected) {
      failures.push_back(wevt::WideToUtf8(channel) + ": " + collected.error());
      continue;
    }
    ++ok_channels;
    for (EventRecord& record : collected.value()) {
      merged.push_back(std::move(record));
    }
  }

  if (ok_channels == 0) {
    std::string detail = "All Event Log channels failed";
    if (!failures.empty()) {
      detail += " — " + failures.front();
    }
    return CollectResult<std::vector<EventRecord>>::Failure(std::move(detail));
  }

  std::sort(merged.begin(), merged.end(), IsNewer);

  if (merged.size() > limit) {
    merged.resize(limit);
  }

  Logger::Instance().Info(
      "EventLogCollector",
      "Multi-channel snapshot events=" + std::to_string(merged.size()) +
          " channels_ok=" + std::to_string(ok_channels) + "/" +
          std::to_string(channels.size()));

  return CollectResult<std::vector<EventRecord>>::Success(std::move(merged));
}

CollectResult<RangeEvents> EventLogCollector::CollectRange(
    const std::vector<std::wstring>& channels, const EventRange& range,
    std::size_t limit) const {
  constexpr DWORD kBatchSize = 64;
  const std::wstring query_text = RangeQuery(range);

  DWORD error = ERROR_SUCCESS;
  const wevt::EvtHandle context = wevt::CreateSystemRenderContext(&error);
  if (!context) {
    return CollectResult<RangeEvents>::Failure(
        "EvtCreateRenderContext failed: " + wevt::FormatWin32Error(error));
  }

  // First only the system values of the newest events of every log, which is
  // fast; messages are formatted for the events that remain after merging.
  struct Candidate {
    EventRecord record;
    wevt::EvtHandle handle;
  };
  std::vector<Candidate> candidates;
  std::size_t readable_channels = 0;
  std::string first_failure;
  for (const std::wstring& channel : channels) {
    const wevt::EvtHandle query = wevt::QueryChannel(
        channel, /*reverse_direction=*/true, &error, query_text);
    if (!query) {
      const std::string failure =
          wevt::WideToUtf8(channel) + ": " + wevt::FormatWin32Error(error);
      Logger::Instance().Warn("EventLogCollector",
                              "Range query failed for " + failure);
      if (first_failure.empty()) first_failure = failure;
      continue;
    }
    ++readable_channels;
    // One more than wanted tells whether something is missing.
    std::size_t read = 0;
    while (read <= limit) {
      std::vector<wevt::EvtHandle> batch = wevt::NextEvents(
          query.get(),
          static_cast<DWORD>(
              std::min<std::size_t>(kBatchSize, limit + 1 - read)),
          &error);
      if (batch.empty()) break;
      read += batch.size();
      for (wevt::EvtHandle& handle : batch) {
        auto record =
            ParseEvtHandle(handle.get(), context.get(), /*format_message=*/false);
        if (record) {
          candidates.push_back({std::move(*record), std::move(handle)});
        }
      }
    }
  }
  if (readable_channels == 0) {
    return CollectResult<RangeEvents>::Failure("No Event Log could be read: " +
                                               first_failure);
  }

  std::sort(candidates.begin(), candidates.end(),
            [](const Candidate& a, const Candidate& b) {
              return IsNewer(a.record, b.record);
            });
  RangeEvents out;
  out.truncated = candidates.size() > limit;
  if (out.truncated) candidates.resize(limit);
  out.events.reserve(candidates.size());
  for (const Candidate& candidate : candidates) {
    auto record = ParseEvtHandle(candidate.handle.get(), context.get());
    if (!record) continue;
    AttachDiagnosticXml(candidate.handle.get(), &*record);
    out.events.push_back(std::move(*record));
  }
  return CollectResult<RangeEvents>::Success(std::move(out));
}

CollectResult<std::optional<EventRecord>> EventLogCollector::CollectByRecordId(
    const std::wstring& channel,
    std::uint64_t record_id,
    bool include_raw_xml) const {
  if (channel.empty()) {
    return CollectResult<std::optional<EventRecord>>::Failure(
        "Channel name is empty");
  }

  std::wstring query = L"*[System[(EventRecordID=";
  query += std::to_wstring(record_id);
  query += L")]]";

  DWORD query_error = ERROR_SUCCESS;
  EVT_HANDLE raw =
      EvtQuery(nullptr, channel.c_str(), query.c_str(), EvtQueryChannelPath);
  if (raw == nullptr) {
    query_error = GetLastError();
    return CollectResult<std::optional<EventRecord>>::Failure(
        "EvtQuery by record id failed: " + wevt::FormatWin32Error(query_error));
  }
  wevt::EvtHandle query_handle{raw};

  DWORD render_error = ERROR_SUCCESS;
  wevt::EvtHandle context = wevt::CreateSystemRenderContext(&render_error);
  if (!context) {
    return CollectResult<std::optional<EventRecord>>::Failure(
        "EvtCreateRenderContext failed: " +
        wevt::FormatWin32Error(render_error));
  }

  DWORD next_error = ERROR_SUCCESS;
  auto events = wevt::NextEvents(query_handle.get(), 1, &next_error);
  if (events.empty()) {
    return CollectResult<std::optional<EventRecord>>::Success(std::nullopt);
  }

  auto parsed =
      ParseEvtHandle(events.front().get(), context.get());
  if (!parsed) {
    return CollectResult<std::optional<EventRecord>>::Failure(
        "Failed to parse event for record id");
  }
  if (include_raw_xml) {
    parsed->raw_xml = wevt::RenderEventXml(events.front().get());
  }
  if (parsed->channel.empty()) {
    parsed->channel = wevt::WideToUtf8(channel);
  }
  return CollectResult<std::optional<EventRecord>>::Success(std::move(parsed));
}

std::optional<EventRecord> EventLogCollector::ParseEvtHandle(
    void* event_handle,
    void* system_render_context,
    bool format_message,
    EventOrigin origin) {
  if (event_handle == nullptr || system_render_context == nullptr) {
    return std::nullopt;
  }

  std::vector<BYTE> buffer;
  DWORD render_error = ERROR_SUCCESS;
  DWORD property_count = 0;
  if (!wevt::RenderSystemValues(static_cast<EVT_HANDLE>(system_render_context),
                                static_cast<EVT_HANDLE>(event_handle), &buffer,
                                &property_count, &render_error)) {
    return std::nullopt;
  }
  if (property_count == 0 || buffer.size() < sizeof(EVT_VARIANT)) {
    return std::nullopt;
  }

  const auto* properties = reinterpret_cast<const EVT_VARIANT*>(buffer.data());
  try {
    EventRecord record =
        ParseSystemProperties(properties, property_count,
                              static_cast<EVT_HANDLE>(event_handle),
                              format_message, origin);
    AttachDiagnosticXml(static_cast<EVT_HANDLE>(event_handle), &record);
    return record;
  } catch (...) {
    return std::nullopt;
  }
}

void EventLogCollector::PrintToConsole(const std::vector<EventRecord>& events) {
  // Prefer UTF-8 so localized Event Log messages render correctly.
  SetConsoleOutputCP(CP_UTF8);

  std::cout
      << "\n========== Event Log Collector (System, newest first) ==========\n"
      << "Count: " << events.size() << "\n\n";

  std::size_t index = 0;
  for (const EventRecord& e : events) {
    ++index;
    std::cout << "--- #" << index << " ---\n"
              << "Timestamp : "
              << (e.timestamp_utc ? *e.timestamp_utc : "(unavailable)") << "\n"
              << "Provider  : " << OrUnavailable(e.provider_name) << "\n"
              << "Event ID  : "
              << (e.event_id ? std::to_string(*e.event_id) : "(unavailable)")
              << "\n"
              << "Level     : " << EventLevelName(e.level) << "\n"
              << "Channel   : " << OrUnavailable(e.channel) << "\n"
              << "Computer  : " << OrUnavailable(e.computer_name) << "\n"
              << "Message   : " << OrUnavailable(e.message) << "\n\n";
  }

  std::cout
      << "================================================================\n\n";
}

}  // namespace pulse
