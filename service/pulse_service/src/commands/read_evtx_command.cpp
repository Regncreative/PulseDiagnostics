#include "commands/read_evtx_command.hpp"

#include "collectors/evtx_file_reader.hpp"
#include "commands/result_file.hpp"
#include "ipc/event_mapper.hpp"
#include "pulse_wire.hpp"

#include <chrono>
#include <cstdint>
#include <utility>

namespace pulse {
namespace {

// Imported events get their own id space so they never collide with live
// events (bookmarks and pins are keyed by event id).
constexpr char kImportedEventIdPrefix[] = "evtx:";

std::int64_t NowUnixMs() {
  return std::chrono::duration_cast<std::chrono::milliseconds>(
             std::chrono::system_clock::now().time_since_epoch())
      .count();
}

/// Frames are capped at kMaxFramePayloadBytes; an event with a huge payload
/// keeps its explanation and loses only its raw XML.
bool AppendEvent(ipc::TimelineEvent event, ResultFile* out) {
  ipc::Envelope envelope;
  envelope.body = event;
  if (out->Append(envelope)) {
    return true;
  }
  if (!out->writable()) {
    return false;
  }
  event.raw_xml.clear();
  envelope.body = std::move(event);
  return out->Append(envelope);
}

}  // namespace

int RunReadEvtxCommand(const std::wstring& input_path,
                       const std::wstring& output_path) {
  if (input_path.empty() || output_path.empty()) {
    WriteCommandError("Usage: PulseService.exe --read-evtx <file.evtx> --out <file>");
    return kReadCommandUsage;
  }

  auto contents = ReadEvtxFile(input_path, kEvtxImportMaxEvents);
  if (!contents) {
    WriteCommandError(contents.error());
    return kReadCommandReadFailed;
  }

  ResultFile result(output_path);
  bool ok = result.writable();
  for (const EventRecord& record : contents.value().events) {
    if (!ok) {
      break;
    }
    ipc::TimelineEvent event = ToTimelineEvent(record);
    event.event_id = kImportedEventIdPrefix + event.event_id;
    ok = AppendEvent(std::move(event), &result);
  }
  if (ok) {
    ipc::TimelineSnapshot end;
    end.requested_limit = static_cast<std::uint32_t>(kEvtxImportMaxEvents);
    end.collected_unix_ms = NowUnixMs();
    ipc::Envelope envelope;
    envelope.body = std::move(end);
    ok = result.Append(envelope);
  }
  if (!ok) {
    WriteCommandError("Could not write the result file");
    return kReadCommandWriteFailed;
  }
  return result.Commit() ? kReadCommandOk : kReadCommandWriteFailed;
}

}  // namespace pulse
