#include "logging/logger.hpp"

#include <chrono>
#include <cstdlib>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <iterator>
#include <string>

#define WIN32_LEAN_AND_MEAN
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

namespace fs = std::filesystem;
using namespace std::chrono_literals;

constexpr std::chrono::sys_days kToday = 2026y / std::chrono::December / 23;

/// An empty temporary folder, so that no test touches the log folder of this PC.
class TemporaryFolder {
 public:
  TemporaryFolder()
      : path_(fs::temp_directory_path() /
              ("pulse-logger-test-" + std::to_string(GetCurrentProcessId()) + "-" +
               std::to_string(
                   fs::file_time_type::clock::now().time_since_epoch().count()))) {
    fs::create_directories(path_);
  }
  ~TemporaryFolder() {
    std::error_code ec;
    fs::remove_all(path_, ec);
  }
  const fs::path& Path() const { return path_; }

 private:
  fs::path path_;
};

std::string ReadBytes(const fs::path& file) {
  std::ifstream in(file, std::ios::binary);
  return {std::istreambuf_iterator<char>(in), std::istreambuf_iterator<char>()};
}

void WriteOldLog(const fs::path& file) {
  std::ofstream(file, std::ios::binary) << "{}\n";
  CHECK(fs::exists(file));
}

size_t CountOf(const std::string& text, const std::string& part) {
  size_t count = 0;
  for (auto at = text.find(part); at != std::string::npos;
       at = text.find(part, at + part.size())) {
    ++count;
  }
  return count;
}

void WritesOneByteOrderMarkAndUtf8Lines() {
  const TemporaryFolder folder;
  auto& logger = pulse::Logger::Instance();
  logger.SetLogDirectory(folder.Path().wstring());
  // "Odmowa dostępu" (Polish, issue #29) as UTF-8 bytes.
  const std::string polish = "Odmowa dost\xC4\x99pu";
  logger.Warn("Test", polish);
  logger.Info("Test", "second line");
  logger.SetLogDirectory(L"");

  fs::path file;
  for (const auto& entry : fs::directory_iterator(folder.Path())) {
    file = entry.path();
  }
  CHECK(!file.empty());
  const std::string bytes = ReadBytes(file);

  // One byte order mark at the start, then plain UTF-8 lines.
  CHECK(bytes.rfind("\xEF\xBB\xBF{", 0) == 0);
  CHECK(bytes.find("\xEF\xBB\xBF", 3) == std::string::npos);
  CHECK(bytes.find(polish) != std::string::npos);
  CHECK(bytes.find("second line") != std::string::npos);
}

void ExpiresByTheDateInTheName() {
  using pulse::IsExpiredServiceLogFile;
  CHECK(!IsExpiredServiceLogFile(L"pulse-service-2026-12-23.jsonl", kToday));  // today
  CHECK(!IsExpiredServiceLogFile(L"pulse-service-2026-12-10.jsonl", kToday));  // 13 days
  CHECK(!IsExpiredServiceLogFile(L"pulse-service-2026-12-09.jsonl", kToday));  // exactly 14
  CHECK(IsExpiredServiceLogFile(L"pulse-service-2026-12-08.jsonl", kToday));   // 15 days
  CHECK(IsExpiredServiceLogFile(L"pulse-service-2025-12-23.jsonl", kToday));
  CHECK(!IsExpiredServiceLogFile(L"pulse-service-2026-12-24.jsonl", kToday));  // future
  CHECK(!IsExpiredServiceLogFile(L"pulse-service-9999-12-31.jsonl", kToday));

  // Across the end of a year and a leap day.
  constexpr std::chrono::sys_days kJanuary = 2027y / std::chrono::January / 5;
  CHECK(!IsExpiredServiceLogFile(L"pulse-service-2026-12-22.jsonl", kJanuary));
  CHECK(IsExpiredServiceLogFile(L"pulse-service-2026-12-21.jsonl", kJanuary));
  CHECK(IsExpiredServiceLogFile(L"pulse-service-2024-02-29.jsonl", kToday));
}

void NeverExpiresOtherNames() {
  for (const wchar_t* name : {
           L"",
           L"notes.txt",
           L"pulse-service-.jsonl",
           L"pulse-service-2020-01-01",
           L"pulse-service-2020-01-01.json",
           L"pulse-service-2020-01-01.jsonl.bak",
           L"pulse-service-2020-01-01-copy.jsonl",
           L"pulse-service-2020-01-01 (1).jsonl",
           L"old-pulse-service-2020-01-01.jsonl",
           L"pulse-app-2020-01-01.jsonl",
           L"Pulse-Service-2020-01-01.jsonl",
           L"pulse-service-2020-1-1.jsonl",
           L"pulse-service-20-01-2020.jsonl",
           L"pulse-service-2020_01_01.jsonl",
           L"pulse-service-2020-01-0x.jsonl",
           L"pulse-service-+020-01-01.jsonl",
           L"pulse-service- 020-01-01.jsonl",
           L"pulse-service-\u0662\u0660\u0662\u0660-01-01.jsonl",  // other digits
           // Right shape, but no such day.
           L"pulse-service-2020-00-10.jsonl",
           L"pulse-service-2020-13-01.jsonl",
           L"pulse-service-2020-01-00.jsonl",
           L"pulse-service-2020-04-31.jsonl",
           L"pulse-service-2021-02-29.jsonl",
       }) {
    CHECK(!pulse::IsExpiredServiceLogFile(name, kToday));
  }
}

void DeletesExpiredFilesAtStartAndOnANewDay() {
  const TemporaryFolder folder;
  const auto old_log = folder.Path() / "pulse-service-2020-01-01.jsonl";
  const auto kept_log = folder.Path() / "pulse-service-2026-12-09.jsonl";
  const auto other_file = folder.Path() / "notes-2020-01-01.jsonl";
  WriteOldLog(old_log);
  WriteOldLog(kept_log);
  WriteOldLog(other_file);

  std::chrono::system_clock::time_point now = kToday + 23h;
  auto& logger = pulse::Logger::Instance();
  logger.SetClockForTesting([&now] { return now; });
  logger.SetLogDirectory(folder.Path().wstring());
  CHECK(!fs::exists(old_log));
  CHECK(fs::exists(kept_log));

  // Lines of the same day do not look for old files.
  WriteOldLog(old_log);
  logger.Info("Test", "first line");
  logger.Info("Test", "second line");
  CHECK(fs::exists(old_log));

  // The first line of the next day does.
  now += 2h;
  logger.Info("Test", "new day");
  CHECK(!fs::exists(old_log));
  CHECK(!fs::exists(kept_log));  // 15 days old now
  CHECK(fs::exists(other_file));
  CHECK(fs::exists(folder.Path() / "pulse-service-2026-12-23.jsonl"));
  CHECK(ReadBytes(folder.Path() / "pulse-service-2026-12-24.jsonl").find("new day") !=
        std::string::npos);
  logger.SetLogDirectory(L"");
}

void LeavesFoldersAndLinksAlone() {
  const TemporaryFolder folder;
  const TemporaryFolder elsewhere;
  const auto file_elsewhere = elsewhere.Path() / "pulse-service-2020-01-01.jsonl";
  WriteOldLog(file_elsewhere);

  // Each has the name of an expired log file, but is none.
  const auto empty_folder = folder.Path() / "pulse-service-2020-01-01.jsonl";
  const auto junction = folder.Path() / "pulse-service-2020-01-02.jsonl";
  const auto file_link = folder.Path() / "pulse-service-2020-01-03.jsonl";
  const auto subfolder = folder.Path() / "archive";
  fs::create_directory(empty_folder);
  fs::create_directory(subfolder);
  WriteOldLog(subfolder / "pulse-service-2020-01-01.jsonl");
  const std::wstring make_junction = L"mklink /J \"" + junction.wstring() + L"\" \"" +
                                     elsewhere.Path().wstring() + L"\" >nul";
  CHECK(_wsystem(make_junction.c_str()) == 0);
  // Windows allows file links only to administrators and in developer mode.
  std::error_code link_error;
  fs::create_symlink(file_elsewhere, file_link, link_error);
  if (link_error) std::cout << "file link not tested: no right to create one\n";

  auto& logger = pulse::Logger::Instance();
  logger.SetClockForTesting([] { return kToday + 12h; });
  logger.SetLogDirectory(folder.Path().wstring());
  logger.SetLogDirectory(L"");

  CHECK(fs::exists(empty_folder));
  CHECK(fs::exists(subfolder / "pulse-service-2020-01-01.jsonl"));
  CHECK(fs::exists(fs::symlink_status(junction)));
  CHECK(link_error || fs::exists(fs::symlink_status(file_link)));
  CHECK(fs::exists(file_elsewhere));
  // They are not reported as files that could not be deleted either.
  CHECK(!fs::exists(folder.Path() / "pulse-service-2026-12-23.jsonl"));
  // Removes the link only, so that cleaning up cannot reach the other folder.
  CHECK(RemoveDirectoryW(junction.c_str()));
}

void KeepsLoggingWhenAFileCannotBeDeleted() {
  const TemporaryFolder folder;
  const auto locked_log = folder.Path() / "pulse-service-2020-01-01.jsonl";
  const auto old_log = folder.Path() / "pulse-service-2020-01-02.jsonl";
  WriteOldLog(locked_log);
  WriteOldLog(old_log);
  // Open without FILE_SHARE_DELETE, as an editor may do.
  const HANDLE lock = CreateFileW(locked_log.c_str(), GENERIC_READ, FILE_SHARE_READ,
                                  nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, nullptr);
  CHECK(lock != INVALID_HANDLE_VALUE);

  std::chrono::system_clock::time_point now = kToday + 12h;
  auto& logger = pulse::Logger::Instance();
  logger.SetClockForTesting([&now] { return now; });
  logger.SetLogDirectory(folder.Path().wstring());
  logger.Info("Test", "still logging");
  CHECK(fs::exists(locked_log));
  CHECK(!fs::exists(old_log));  // the next file is not skipped

  now += 24h;
  logger.Info("Test", "still logging");
  CHECK(fs::exists(locked_log));

  // Logged on the first day only, with the name and the reason.
  const auto first_day = ReadBytes(folder.Path() / "pulse-service-2026-12-23.jsonl");
  const auto second_day = ReadBytes(folder.Path() / "pulse-service-2026-12-24.jsonl");
  const std::string reason =
      "pulse-service-2020-01-01.jsonl (error " + std::to_string(ERROR_SHARING_VIOLATION) + ")";
  CHECK(CountOf(first_day, reason) == 1);
  CHECK(CountOf(second_day, "pulse-service-2020-01-01.jsonl") == 0);
  CHECK(CountOf(first_day, "still logging") == 1);
  CHECK(CountOf(second_day, "still logging") == 1);

  // Deleted at the next attempt once it is free.
  CloseHandle(lock);
  now += 24h;
  logger.Info("Test", "third day");
  CHECK(!fs::exists(locked_log));
  logger.SetLogDirectory(L"");
}

}  // namespace

int main() {
  WritesOneByteOrderMarkAndUtf8Lines();
  ExpiresByTheDateInTheName();
  NeverExpiresOtherNames();
  DeletesExpiredFilesAtStartAndOnANewDay();
  LeavesFoldersAndLinksAlone();
  KeepsLoggingWhenAFileCannotBeDeleted();
  std::cout << "logger_tests passed\n";
  return 0;
}
