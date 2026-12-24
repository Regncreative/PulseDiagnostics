// The recorder end to end with a real file: minutes arrive, the setting and
// deletion survive a restart, a damaged file is replaced, and another user's
// apps stay unnamed (ADR-018 A2 to A7).

#include "metrics/metric_recorder.hpp"
#include "metrics/sign_in_tracker.hpp"

#include <chrono>
#include <cstdint>
#include <cstdlib>
#include <filesystem>
#include <fstream>
#include <functional>
#include <iostream>
#include <string>
#include <thread>

#define WIN32_LEAN_AND_MEAN
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <Windows.h>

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

using pulse::MetricRecorder;
using pulse::MetricSample;
using pulse::ProcessUsage;
using pulse::Resource;
using pulse::SignInTracker;
using pulse::ipc::RecordingProblem;

constexpr std::int64_t kMinuteMs = 60'000;
constexpr std::uint32_t kAliceSession = 1;
constexpr std::uint32_t kBobSession = 2;

std::size_t At(Resource resource) { return static_cast<std::size_t>(resource); }

ProcessUsage Process(const std::string& name, std::uint32_t session,
                     double cpu) {
  ProcessUsage process;
  process.name = name;
  process.session_id = session;
  process.values[At(Resource::Cpu)] = cpu;
  return process;
}

std::string UserOf(std::uint32_t session) {
  if (session == kAliceSession) return "S-1-5-21-1-1001";
  if (session == kBobSession) return "S-1-5-21-1-1002";
  return {};
}

bool WaitFor(const std::function<bool()>& condition) {
  for (int i = 0; i < 100; ++i) {
    if (condition()) return true;
    std::this_thread::sleep_for(std::chrono::milliseconds(50));
  }
  return false;
}

std::int64_t NowMinute() {
  using namespace std::chrono;
  return duration_cast<minutes>(system_clock::now().time_since_epoch()).count();
}

/// Two samples of each minute, a few milliseconds apart: their timestamps
/// decide the minute, the tick count only how much they weigh.
void Record(MetricRecorder* recorder, std::int64_t first_minute, int count) {
  MetricSample sample;
  sample.totals[At(Resource::Cpu)] = 50;
  sample.processes = {Process("service.exe", 0, 5),
                      Process("game.exe", kAliceSession, 30),
                      Process("mail.exe", kBobSession, 10)};
  for (int i = 0; i <= count; ++i) {
    for (const std::int64_t offset : {1'000, 2'000}) {
      sample.unix_ms = (first_minute + i) * kMinuteMs + offset;
      recorder->Add(sample);
      std::this_thread::sleep_for(std::chrono::milliseconds(20));
    }
  }
}

MetricRecorder::Options OptionsFor(const std::filesystem::path& folder) {
  return {.folder = folder.wstring(), .session_user = UserOf, .on_changed = [] {}};
}

void TracksSignIns() {
  SignInTracker tracker;
  tracker.Reset(7);
  const std::vector<ProcessUsage> both = {
      Process("a.exe", 0, 0), Process("b.exe", kAliceSession, 0),
      Process("c.exe", kBobSession, 0), Process("d.exe", kAliceSession, 0)};
  CHECK((tracker.Assign(both) == std::vector<std::int64_t>{0, 7, 8, 7}));
  CHECK(tracker.WithoutOwner().size() == 2);
  const auto alice = tracker.WithoutOwner().front();
  CHECK(tracker.IsRunning(alice));
  tracker.SetOwned(alice);
  CHECK(tracker.WithoutOwner().size() == 1);

  // The user of the sign-in screen's session signs in: still the same one.
  tracker.OnSignedIn(kBobSession);
  CHECK(tracker.Assign(both)[2] == 8);
  // Windows gives a session to somebody else: a new sign-in, no owner.
  tracker.OnSignedIn(kAliceSession);
  CHECK(!tracker.IsRunning(alice));
  CHECK(tracker.Assign(both)[1] == 9);
  tracker.OnSignedOut(kBobSession);
  CHECK(tracker.Assign(both)[2] == 10);
  // A session without processes has ended, even if nobody said so.
  (void)tracker.Assign({both[0], both[1]});
  CHECK(tracker.Assign(both)[2] == 11);
  // A failed reading ends nothing.
  (void)tracker.Assign({});
  CHECK(tracker.Assign(both)[1] == 9);
}

void RecordsAndRestarts(const std::filesystem::path& folder) {
  const std::int64_t first = NowMinute() - 30;
  {
    MetricRecorder recorder(OptionsFor(folder));
    recorder.Start();
    CHECK(WaitFor([&] { return recorder.recording(); }));
    Record(&recorder, first, 3);
    CHECK(WaitFor([&] {
      return recorder.Read(first, first + 10, 100).points.size() == 3;
    }));
    // Owners are looked up right after a minute is written.
    CHECK(WaitFor([&] {
      return recorder.ReadApps(first, UserOf(kAliceSession)).apps.size() == 2;
    }));
    const auto apps = recorder.ReadApps(first, UserOf(kAliceSession));
    CHECK(apps.has_other_users);
    CHECK(apps.other_users[At(Resource::Cpu)] == 100);
    recorder.Stop();
    CHECK(!recorder.recording());
  }
  // The unfinished fourth minute was written when the service stopped.
  MetricRecorder recorder(OptionsFor(folder));
  recorder.Start();
  CHECK(recorder.Read(first, first + 10, 100).points.size() == 4);
  const auto status = recorder.Status();
  CHECK(status.enabled);
  CHECK(status.problem == RecordingProblem::None);
  CHECK(status.oldest_unix_ms == first * kMinuteMs);
  CHECK(status.file_bytes > 0);
  CHECK(status.retention_days == 7);
  // Apps of an earlier start of the service still belong to their user.
  CHECK(recorder.ReadApps(first, UserOf(kBobSession)).apps.size() == 2);
}

void TurnsOffAndDeletes(const std::filesystem::path& folder) {
  const std::int64_t first = NowMinute() - 10;
  {
    MetricRecorder recorder(OptionsFor(folder));
    recorder.Start();
    CHECK(WaitFor([&] { return recorder.recording(); }));
    // Off without deleting: nothing new, what exists stays readable.
    const auto off = recorder.Set(false, false);
    CHECK(!off.enabled);
    CHECK(off.oldest_unix_ms != 0);
    CHECK(!recorder.recording());
    Record(&recorder, first, 2);
    CHECK(recorder.Read(first, first + 5, 100).points.empty());
  }
  {
    MetricRecorder recorder(OptionsFor(folder));
    CHECK(!recorder.Status().enabled);
    recorder.Start();
    const auto deleted = recorder.Set(false, true);
    CHECK(!deleted.enabled);
    CHECK(deleted.oldest_unix_ms == 0);
    CHECK(deleted.file_bytes == 0);
    CHECK(!std::filesystem::exists(folder / L"metrics.db"));

    CHECK(recorder.Set(true, false).enabled);
    CHECK(recorder.recording());
    Record(&recorder, first, 1);
    CHECK(WaitFor([&] {
      return recorder.Read(first, first + 5, 100).points.size() == 1;
    }));
    // Deleting while it records goes on with an empty history.
    CHECK(recorder.Set(true, true).oldest_unix_ms == 0);
    CHECK(recorder.recording());
  }
}

void ReplacesDamagedFile(const std::filesystem::path& folder) {
  for (const wchar_t* name : {L"metrics.db-wal", L"metrics.db-shm"}) {
    std::filesystem::remove(folder / name);
  }
  std::ofstream(folder / L"metrics.db", std::ios::binary)
      << std::string(8192, 'x');
  MetricRecorder recorder(OptionsFor(folder));
  recorder.Start();
  CHECK(WaitFor([&] { return recorder.recording(); }));
  const auto status = recorder.Status();
  CHECK(status.enabled);
  CHECK(status.problem == RecordingProblem::OlderDamaged);
  CHECK(status.problem_since_unix_ms > 0);
  CHECK(std::filesystem::exists(folder / L"metrics-damaged.db"));
  // Deleting the history deletes the damaged one too.
  CHECK(recorder.Set(true, true).problem == RecordingProblem::None);
  CHECK(!std::filesystem::exists(folder / L"metrics-damaged.db"));
}

void ReportsUnusableFolder(const std::filesystem::path& root) {
  std::ofstream(root / L"taken") << "x";
  MetricRecorder recorder(OptionsFor(root / L"taken"));
  recorder.Start();
  const auto status = recorder.Status();
  CHECK(status.problem == RecordingProblem::FolderNotClosed);
  CHECK(!recorder.recording());
  CHECK(recorder.Set(true, true).problem == RecordingProblem::FolderNotClosed);

  MetricRecorder never({.folder = L"", .session_user = UserOf, .on_changed = [] {}});
  never.Start();
  CHECK(!never.Status().enabled);
  CHECK(!never.Set(true, false).enabled);
}

}  // namespace

int main() {
  const std::filesystem::path root =
      std::filesystem::temp_directory_path() /
      ("pulse_metric_recorder_" + std::to_string(GetCurrentProcessId()));
  std::filesystem::create_directories(root);
  const std::filesystem::path folder = root / L"history";
  TracksSignIns();
  RecordsAndRestarts(folder);
  TurnsOffAndDeletes(folder);
  ReplacesDamagedFile(folder);
  ReportsUnusableFolder(root);
  std::error_code ignored;
  std::filesystem::remove_all(root, ignored);
  std::cout << "metric_recorder_tests passed\n";
  return 0;
}
