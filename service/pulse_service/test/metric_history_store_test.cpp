// The history file: what is written comes back, old minutes go, users see only
// their own apps by name, and damage is told apart from a full disk
// (ADR-018 A3 to A7).

#include "storage/metric_history_store.hpp"

#include <cstdint>
#include <cstdlib>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <string>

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

using pulse::MetricHistoryStore;
using pulse::MinuteApp;
using pulse::MinuteRecord;
using pulse::Resource;
using pulse::StoreStatus;

constexpr std::int64_t kNoon = 29'000'000;
const std::string kAlice = "S-1-5-21-1-2-3-1001";
const std::string kBob = "S-1-5-21-1-2-3-1002";

std::size_t At(Resource resource) { return static_cast<std::size_t>(resource); }

MinuteRecord Minute(std::int64_t minute, std::int64_t cpu) {
  MinuteRecord record;
  record.minute_utc = minute;
  record.totals[At(Resource::Cpu)] = {cpu, cpu * 2};
  record.totals[At(Resource::Disk)] = {cpu * 1000, cpu * 5000};
  return record;
}

MinuteApp App(const std::string& name, std::int64_t sign_in, std::int64_t cpu) {
  MinuteApp app;
  app.executable = name;
  app.sign_in = sign_in;
  app.average[At(Resource::Cpu)] = cpu;
  return app;
}

/// An empty folder of this test run, removed at the end.
class TestFolder {
 public:
  TestFolder()
      : path_(std::filesystem::temp_directory_path() /
              ("pulse_metric_history_" +
               std::to_string(GetCurrentProcessId()))) {
    std::filesystem::create_directories(path_);
  }
  ~TestFolder() {
    std::error_code ignored;
    std::filesystem::remove_all(path_, ignored);
  }
  [[nodiscard]] std::wstring File(const wchar_t* name) const {
    return (path_ / name).wstring();
  }

 private:
  std::filesystem::path path_;
};

void KeepsMinutesAcrossRestart(const TestFolder& folder) {
  const std::wstring path = folder.File(L"minutes.db");
  {
    MetricHistoryStore store;
    CHECK(store.Open(path) == StoreStatus::Ok);
    CHECK(!store.Extent().oldest_minute_utc.has_value());
    CHECK(store.Write(Minute(kNoon, 100)) == StoreStatus::Ok);
    CHECK(store.Write(Minute(kNoon + 1, 200)) == StoreStatus::Ok);
    // The clock was set back: the minute that exists is kept.
    CHECK(store.Write(Minute(kNoon, 900)) == StoreStatus::Ok);
  }
  MetricHistoryStore store;
  CHECK(store.Open(path) == StoreStatus::Ok);
  const auto range = store.Read(kNoon - 5, kNoon + 5, 100);
  CHECK(range.minutes_per_point == 1);
  CHECK(range.points.size() == 2);
  CHECK(range.points[0].minute_utc == kNoon);
  CHECK(range.points[0].totals[At(Resource::Cpu)].average == 100);
  CHECK(range.points[0].totals[At(Resource::Cpu)].maximum == 200);
  // Not reported stays missing.
  CHECK(!range.points[0].totals[At(Resource::Gpu)].average.has_value());
  CHECK(store.Extent().oldest_minute_utc == kNoon);
  CHECK(store.Extent().highest_disk == 200'000);
}

void JoinsMinutesIntoPoints(const TestFolder& folder) {
  MetricHistoryStore store;
  CHECK(store.Open(folder.File(L"points.db")) == StoreStatus::Ok);
  for (int i = 0; i < 60; ++i) {
    // Minutes 20 to 29 are missing, as if the PC had slept.
    if (i >= 20 && i < 30) continue;
    CHECK(store.Write(Minute(kNoon + i, i == 5 ? 500 : 100)) ==
          StoreStatus::Ok);
  }
  const auto range = store.Read(kNoon, kNoon + 59, 6);
  CHECK(range.minutes_per_point == 10);
  CHECK(range.points.size() == 5);
  CHECK(range.points[0].minute_utc == kNoon);
  CHECK(range.points[0].totals[At(Resource::Cpu)].average == 140);
  CHECK(range.points[0].totals[At(Resource::Cpu)].maximum == 1000);
  CHECK(range.points[2].minute_utc == kNoon + 30);
  CHECK(store.Read(kNoon + 100, kNoon + 200, 6).points.empty());
  CHECK(store.Read(kNoon, kNoon - 1, 6).points.empty());
}

void NamesOnlyOwnApps(const TestFolder& folder) {
  MetricHistoryStore store;
  CHECK(store.Open(folder.File(L"apps.db")) == StoreStatus::Ok);
  CHECK(store.NextSignIn() == 1);
  MinuteRecord record = Minute(kNoon, 100);
  record.apps = {App("service.exe", pulse::kNoSignIn, 5), App("game.exe", 1, 40),
                 App("mail.exe", 2, 30), App("early.exe", 3, 7)};
  CHECK(store.Write(record) == StoreStatus::Ok);
  CHECK(store.SetOwner(1, kAlice) == StoreStatus::Ok);
  CHECK(store.SetOwner(2, kBob) == StoreStatus::Ok);
  CHECK(store.NextSignIn() == 4);

  const auto alice = store.ReadApps(kNoon, kAlice);
  CHECK(alice.recorded);
  CHECK(alice.apps.size() == 2);
  for (const MinuteApp& app : alice.apps) {
    CHECK(app.executable == "service.exe" || app.executable == "game.exe");
  }
  // Bob's app and the one whose user is not known yet.
  CHECK(alice.has_other_users);
  CHECK(alice.other_users[At(Resource::Cpu)] == 37);

  // A user Pulse does not know sees only Windows and services.
  for (const std::string& viewer : {std::string(), std::string("S-1-5-20")}) {
    const auto nobody = store.ReadApps(kNoon, viewer);
    CHECK(nobody.apps.size() == 1);
    CHECK(nobody.apps[0].executable == "service.exe");
    CHECK(nobody.other_users[At(Resource::Cpu)] == 77);
  }

  // Nobody can take over a sign-in that has an owner.
  CHECK(store.SetOwner(1, kBob) == StoreStatus::Ok);
  CHECK(store.ReadApps(kNoon, kBob).apps.size() == 2);
  CHECK(store.ReadApps(kNoon, kAlice).apps.size() == 2);

  CHECK(!store.ReadApps(kNoon + 1, kAlice).recorded);
}

void RemovesOldMinutes(const TestFolder& folder) {
  MetricHistoryStore store;
  CHECK(store.Open(folder.File(L"purge.db")) == StoreStatus::Ok);
  for (int i = 0; i < 4; ++i) {
    MinuteRecord record = Minute(kNoon + i, 100);
    record.apps = {App("app" + std::to_string(i) + ".exe", i + 1, 10)};
    CHECK(store.Write(record) == StoreStatus::Ok);
    CHECK(store.SetOwner(i + 1, kAlice) == StoreStatus::Ok);
  }
  CHECK(store.PurgeBefore(kNoon + 2) == StoreStatus::Ok);
  CHECK(store.Extent().oldest_minute_utc == kNoon + 2);
  CHECK(!store.ReadApps(kNoon + 1, kAlice).recorded);
  CHECK(store.ReadApps(kNoon + 2, kAlice).apps.size() == 1);
  // Numbers of sign-ins are never used twice.
  CHECK(store.PurgeBefore(kNoon + 100) == StoreStatus::Ok);
  CHECK(store.NextSignIn() == 5);
}

void TellsDamageFromOtherFailures(const TestFolder& folder) {
  const std::wstring damaged = folder.File(L"damaged.db");
  std::ofstream(std::filesystem::path(damaged), std::ios::binary)
      << std::string(8192, 'x');
  MetricHistoryStore store;
  CHECK(store.Open(damaged) == StoreStatus::Damaged);
  CHECK(!store.is_open());
  CHECK(!store.last_error().empty());
  // Nothing keeps the file open, so it can be put aside.
  std::error_code rename_error;
  std::filesystem::rename(damaged, damaged + L".old", rename_error);
  CHECK(!rename_error);

  CHECK(store.Open(folder.File(L"no such folder\\metrics.db")) ==
        StoreStatus::Failed);
  CHECK(store.Write(Minute(kNoon, 1)) == StoreStatus::Failed);
  CHECK(store.Read(kNoon, kNoon, 1).points.empty());
}

void WeekStaysSmall(const TestFolder& folder) {
  // Two busy days; a week must stay well below the limit of the file.
  constexpr int kMinutes = 300;
  constexpr int kMinutesPerWeek = 7 * 24 * 60;
  const std::wstring path = folder.File(L"size.db");
  {
    MetricHistoryStore store;
    CHECK(store.Open(path) == StoreStatus::Ok);
    for (int i = 0; i < kMinutes; ++i) {
      MinuteRecord record = Minute(kNoon + i, 100 + i);
      for (int a = 0; a < 40; ++a) {
        MinuteApp app = App("application" + std::to_string(a) + ".exe", 1, a);
        app.average = {a + i, 100 + a, 1'000'000 + i, 2'000'000 + a, a};
        record.apps.push_back(app);
      }
      CHECK(store.Write(record) == StoreStatus::Ok);
    }
  }
  const auto bytes = std::filesystem::file_size(std::filesystem::path(path));
  CHECK(bytes * kMinutesPerWeek / kMinutes <
        MetricHistoryStore::kMaxFileBytes / 2);
}

}  // namespace

int main() {
  const TestFolder folder;
  KeepsMinutesAcrossRestart(folder);
  JoinsMinutesIntoPoints(folder);
  NamesOnlyOwnApps(folder);
  RemovesOldMinutes(folder);
  TellsDamageFromOtherFailures(folder);
  WeekStaysSmall(folder);
  std::cout << "metric_history_store_tests passed\n";
  return 0;
}
