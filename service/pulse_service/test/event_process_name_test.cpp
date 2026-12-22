// An event only holds the ID of its process. Windows gives the ID of an ended
// process to a new one, so the name must not come from whichever process has
// the ID now, and never from this PC for the events of a log file.

#include "collectors/evtx_file_reader.hpp"
#include "windows/wevt_helpers.hpp"

#include <algorithm>
#include <cstddef>
#include <cstdlib>
#include <filesystem>
#include <iostream>
#include <string>

#define WIN32_LEAN_AND_MEAN
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <Windows.h>
#include <winevt.h>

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

using pulse::wevt::TryProcessImageNameAt;

constexpr char kThisProgram[] = "event_process_name_tests.exe";
constexpr std::size_t kMaxFileEvents = 500;

FILETIME CreationTimeOfThisProcess() {
  FILETIME created{};
  FILETIME exited{};
  FILETIME kernel{};
  FILETIME user{};
  CHECK(GetProcessTimes(GetCurrentProcess(), &created, &exited, &kernel, &user));
  return created;
}

/// `time` moved by `ticks` of 100 nanoseconds.
FILETIME Moved(const FILETIME& time, long long ticks) {
  ULARGE_INTEGER value{};
  value.LowPart = time.dwLowDateTime;
  value.HighPart = time.dwHighDateTime;
  value.QuadPart += static_cast<ULONGLONG>(ticks);
  return FILETIME{value.LowPart, value.HighPart};
}

void NamesTheProcessThatHadTheIdThen() {
  const DWORD id = GetCurrentProcessId();
  const FILETIME created = CreationTimeOfThisProcess();
  FILETIME now{};
  GetSystemTimeAsFileTime(&now);

  CHECK(TryProcessImageNameAt(id, now) == kThisProgram);
  CHECK(TryProcessImageNameAt(id, created) == kThisProgram);
}

void DoesNotNameALaterProcess() {
  // Whatever had this ID before this process started was another process.
  const DWORD id = GetCurrentProcessId();
  const FILETIME created = CreationTimeOfThisProcess();

  CHECK(TryProcessImageNameAt(id, Moved(created, -1)).empty());
  CHECK(TryProcessImageNameAt(id, FILETIME{}).empty());
  CHECK(TryProcessImageNameAt(0, created).empty());
}

/// Exports events of the last week from this PC's System log. Services that
/// still run wrote some of them, so their process IDs do resolve here.
void LogFileEventsGetNoProcessName() {
  const std::filesystem::path file =
      std::filesystem::temp_directory_path() /
      ("pulse_event_process_name_" + std::to_string(GetCurrentProcessId()) +
       ".evtx");
  std::error_code ignored;
  std::filesystem::remove(file, ignored);
  CHECK(EvtExportLog(
      nullptr, L"System",
      L"*[System[TimeCreated[timediff(@SystemTime) <= 604800000]]]",
      file.c_str(), EvtExportLogChannelPath));

  const auto contents = pulse::ReadEvtxFile(file.wstring(), kMaxFileEvents);
  std::filesystem::remove(file, ignored);

  CHECK(contents.ok());
  const auto& events = contents.value().events;
  CHECK(std::any_of(events.begin(), events.end(), [](const auto& event) {
    return event.process_id.value_or(0) != 0;
  }));
  for (const auto& event : events) {
    CHECK(event.process_name.empty());
  }
}

}  // namespace

int main() {
  NamesTheProcessThatHadTheIdThen();
  DoesNotNameALaterProcess();
  LogFileEventsGetNoProcessName();
  std::cout << "event_process_name_tests passed\n";
  return 0;
}
