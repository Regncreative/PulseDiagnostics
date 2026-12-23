#pragma once

#include <chrono>
#include <functional>
#include <mutex>
#include <set>
#include <string>
#include <string_view>

namespace pulse {

enum class LogLevel { Debug, Info, Warn, Error, Fatal };

/// Days a daily service log file is kept. The app keeps its own log files for
/// the same time (kAppLogRetentionDays in app_log_file.dart).
inline constexpr std::chrono::days kServiceLogRetention{14};

/// Whether `file_name` is a daily service log file, exactly
/// `pulse-service-YYYY-MM-DD.jsonl` with a valid date, whose date is more than
/// kServiceLogRetention before `today` (UTC). False for every other name.
bool IsExpiredServiceLogFile(std::wstring_view file_name,
                             std::chrono::sys_days today);

/// Writes one JSON line per message to stderr and to the log file of the day.
///
/// Deletes its own expired files (IsExpiredServiceLogFile) when the log
/// directory is set, and when the first line of a new day is written.
class Logger {
 public:
  using Clock = std::function<std::chrono::system_clock::time_point()>;

  static Logger& Instance();

  void SetLevel(LogLevel level);
  /// Creates `dir` if needed and deletes the expired log files in it. An empty
  /// `dir` stops writing to files.
  void SetLogDirectory(const std::wstring& dir);
  /// Replaces the system clock, so that tests can begin a new day.
  void SetClockForTesting(Clock clock);
  void Log(LogLevel level, const std::string& component, const std::string& message);

  void Debug(const std::string& component, const std::string& message);
  void Info(const std::string& component, const std::string& message);
  void Warn(const std::string& component, const std::string& message);
  void Error(const std::string& component, const std::string& message);

 private:
  Logger() = default;

  // The functions below expect mu_ to be held.
  void WriteLine(LogLevel level, const std::string& component,
                 const std::string& message);
  void DeleteExpiredLogFiles();

  LogLevel level_ = LogLevel::Info;
  std::wstring log_dir_;
  Clock clock_ = std::chrono::system_clock::now;
  /// UTC day of the last DeleteExpiredLogFiles.
  std::chrono::sys_days last_cleanup_day_{};
  /// Expired files that could not be deleted. Each is logged only once.
  std::set<std::wstring> reported_undeletable_files_;
  std::mutex mu_;
};

}  // namespace pulse
