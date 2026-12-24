#include "logging/logger.hpp"

#include <chrono>
#include <cstdio>
#include <filesystem>
#include <format>
#include <fstream>
#include <iomanip>
#include <iostream>
#include <optional>
#include <sstream>
#include <utility>
#include <vector>

#define WIN32_LEAN_AND_MEAN
#include <Windows.h>

namespace pulse {
namespace {

/// UTF-8 byte order mark (EF BB BF) written at the start of each log file.
constexpr const char* kUtf8ByteOrderMark = "\xEF\xBB\xBF";

/// A daily log file is named prefix + UTC date (YYYY-MM-DD) + suffix.
constexpr std::wstring_view kLogFilePrefix = L"pulse-service-";
constexpr std::wstring_view kLogFileDatePattern = L"YYYY-MM-DD";
constexpr std::wstring_view kLogFileSuffix = L".jsonl";

constexpr const char* kLogComponent = "Logger";

const char* LevelName(LogLevel level) {
  switch (level) {
    case LogLevel::Debug:
      return "debug";
    case LogLevel::Info:
      return "info";
    case LogLevel::Warn:
      return "warn";
    case LogLevel::Error:
      return "error";
    case LogLevel::Fatal:
      return "fatal";
  }
  return "info";
}

std::string EscapeJson(const std::string& s) {
  std::string out;
  out.reserve(s.size());
  for (char c : s) {
    switch (c) {
      case '\\':
        out += "\\\\";
        break;
      case '"':
        out += "\\\"";
        break;
      case '\n':
        out += "\\n";
        break;
      case '\r':
        out += "\\r";
        break;
      case '\t':
        out += "\\t";
        break;
      default:
        out += c;
        break;
    }
  }
  return out;
}

std::string UtcTimestamp(std::chrono::system_clock::time_point now) {
  const auto t = std::chrono::system_clock::to_time_t(now);
  std::tm tm{};
  gmtime_s(&tm, &t);
  const auto ms = std::chrono::duration_cast<std::chrono::milliseconds>(
                      now.time_since_epoch()) %
                  1000;
  std::ostringstream oss;
  oss << std::put_time(&tm, "%Y-%m-%dT%H:%M:%S") << '.' << std::setfill('0')
      << std::setw(3) << ms.count() << 'Z';
  return oss.str();
}

std::chrono::sys_days UtcDay(std::chrono::system_clock::time_point now) {
  return std::chrono::floor<std::chrono::days>(now);
}

std::wstring LogFileName(std::chrono::sys_days day) {
  return std::format(L"{}{:%Y-%m-%d}{}", kLogFilePrefix, day, kLogFileSuffix);
}

/// The date in the name of a daily log file, or nothing for any other name.
std::optional<std::chrono::sys_days> LogFileDay(std::wstring_view file_name) {
  if (file_name.size() != kLogFilePrefix.size() + kLogFileDatePattern.size() +
                              kLogFileSuffix.size() ||
      !file_name.starts_with(kLogFilePrefix) ||
      !file_name.ends_with(kLogFileSuffix)) {
    return std::nullopt;
  }
  const auto date =
      file_name.substr(kLogFilePrefix.size(), kLogFileDatePattern.size());
  int year = 0;
  unsigned month = 0;
  unsigned day = 0;
  for (size_t i = 0; i < date.size(); ++i) {
    const wchar_t expected = kLogFileDatePattern[i];
    if (expected == L'-') {
      if (date[i] != L'-') return std::nullopt;
      continue;
    }
    if (date[i] < L'0' || date[i] > L'9') return std::nullopt;
    const int digit = date[i] - L'0';
    if (expected == L'Y') year = year * 10 + digit;
    if (expected == L'M') month = month * 10 + digit;
    if (expected == L'D') day = day * 10 + digit;
  }
  const std::chrono::year_month_day parsed{
      std::chrono::year{year}, std::chrono::month{month}, std::chrono::day{day}};
  if (!parsed.ok()) return std::nullopt;
  return std::chrono::sys_days{parsed};
}

/// The names of the expired log files directly in `dir`.
std::vector<std::wstring> FindExpiredLogFiles(const std::filesystem::path& dir,
                                              std::chrono::sys_days today,
                                              std::error_code& ec) {
  std::vector<std::wstring> expired;
  std::filesystem::directory_iterator entry(dir, ec);
  while (!ec && entry != std::filesystem::directory_iterator{}) {
    auto name = entry->path().filename().wstring();
    if (IsExpiredServiceLogFile(name, today)) expired.push_back(std::move(name));
    entry.increment(ec);
  }
  return expired;
}

/// Whether `path` is an ordinary file: no directory, link or other reparse
/// point. GetFileAttributesW describes a link itself, not its target.
bool IsOrdinaryFile(const std::filesystem::path& path) {
  const DWORD attributes = GetFileAttributesW(path.c_str());
  return attributes != INVALID_FILE_ATTRIBUTES &&
         (attributes & (FILE_ATTRIBUTE_DIRECTORY | FILE_ATTRIBUTE_REPARSE_POINT)) == 0;
}

}  // namespace

bool IsExpiredServiceLogFile(std::wstring_view file_name,
                             std::chrono::sys_days today) {
  const auto day = LogFileDay(file_name);
  return day && today - *day > kServiceLogRetention;
}

Logger& Logger::Instance() {
  static Logger logger;
  return logger;
}

void Logger::SetLevel(LogLevel level) { level_ = level; }

void Logger::SetLogDirectory(const std::wstring& dir) {
  std::lock_guard lock(mu_);
  log_dir_ = dir;
  std::error_code ec;
  std::filesystem::create_directories(dir, ec);
  DeleteExpiredLogFiles();
}

void Logger::SetClockForTesting(Clock clock) {
  std::lock_guard lock(mu_);
  clock_ = std::move(clock);
}

void Logger::Log(LogLevel level, const std::string& component,
                 const std::string& message) {
  if (static_cast<int>(level) < static_cast<int>(level_)) return;
  std::lock_guard lock(mu_);
  WriteLine(level, component, message);
  if (UtcDay(clock_()) != last_cleanup_day_) DeleteExpiredLogFiles();
}

void Logger::WriteLine(LogLevel level, const std::string& component,
                       const std::string& message) {
  const auto now = clock_();
  std::ostringstream line;
  line << "{\"timestamp\":\"" << UtcTimestamp(now) << "\",\"level\":\""
       << LevelName(level) << "\",\"component\":\"" << EscapeJson(component)
       << "\",\"message\":\"" << EscapeJson(message) << "\"}";
  const std::string text = line.str();

  std::fwrite(text.c_str(), 1, text.size(), stderr);
  std::fwrite("\n", 1, 1, stderr);
  std::fflush(stderr);

  if (log_dir_.empty()) return;
  const auto path = std::filesystem::path(log_dir_) / LogFileName(UtcDay(now));
  std::error_code ec;
  const bool new_file = !std::filesystem::exists(path, ec) ||
                        std::filesystem::file_size(path, ec) == 0;
  std::ofstream f(path, std::ios::app | std::ios::binary);
  if (!f) return;
  if (new_file) {
    // Lines are UTF-8. The byte order mark lets Notepad, PowerShell 5
    // and other Windows tools read localized messages correctly
    // instead of assuming the ANSI code page (issue #29).
    f << kUtf8ByteOrderMark;
  }
  f << text << '\n';
}

void Logger::DeleteExpiredLogFiles() {
  if (log_dir_.empty()) return;
  const std::filesystem::path dir(log_dir_);
  const auto today = UtcDay(clock_());
  last_cleanup_day_ = today;

  std::error_code ec;
  const auto expired = FindExpiredLogFiles(dir, today, ec);
  if (ec) {
    WriteLine(LogLevel::Warn, kLogComponent,
              "Could not look for old log files (error " +
                  std::to_string(ec.value()) + "). Pulse tries again tomorrow.");
  }
  for (const auto& name : expired) {
    const auto path = dir / name;
    if (!IsOrdinaryFile(path) || DeleteFileW(path.c_str())) continue;
    const DWORD error = GetLastError();
    if (!reported_undeletable_files_.insert(name).second) continue;
    // IsExpiredServiceLogFile accepts only ASCII names, so string() is exact.
    WriteLine(LogLevel::Warn, kLogComponent,
              "Could not delete the old log file " + path.filename().string() +
                  " (error " + std::to_string(error) +
                  "). Pulse tries again every day and when the service starts.");
  }
}

void Logger::Debug(const std::string& c, const std::string& m) {
  Log(LogLevel::Debug, c, m);
}
void Logger::Info(const std::string& c, const std::string& m) {
  Log(LogLevel::Info, c, m);
}
void Logger::Warn(const std::string& c, const std::string& m) {
  Log(LogLevel::Warn, c, m);
}
void Logger::Error(const std::string& c, const std::string& m) {
  Log(LogLevel::Error, c, m);
}

}  // namespace pulse
