#pragma once

#include "metrics/minute_aggregator.hpp"

#include <array>
#include <cstdint>
#include <optional>
#include <string>
#include <vector>

struct sqlite3;

namespace pulse {

/// Several minutes in one point: the average of their averages and the
/// highest of their maxima, so spikes survive.
struct HistoryPoint {
  std::int64_t minute_utc = 0;  // first minute the point covers
  std::array<MinuteTotal, kResourceCount> totals;
};

struct HistoryRange {
  std::uint32_t minutes_per_point = 1;
  std::vector<HistoryPoint> points;  // oldest first; minutes without data miss
};

/// What the whole history holds, for scales and empty states.
struct HistoryExtent {
  std::optional<std::int64_t> oldest_minute_utc;
  /// Highest minute average of disk and network, in bytes per second.
  std::int64_t highest_disk = 0;
  std::int64_t highest_network = 0;
};

/// The apps of one minute, as one user may see them.
struct AppsOfMinute {
  bool recorded = false;
  std::vector<MinuteApp> apps;  // sign_in is kNoSignIn for Windows' own
  /// Sum of the apps that other users ran; they are not named.
  bool has_other_users = false;
  StoredValues other_users{};
};

enum class StoreStatus {
  Ok,
  /// winsqlite3.dll is missing or lacks something this file needs.
  Unavailable,
  /// The file is damaged or not a history file.
  Damaged,
  /// Disk full, no permission, or another passing problem.
  Failed,
};

/// metrics.db: a week of minutes in the SQLite that is part of Windows
/// (winsqlite3.dll, ADR-018 A3). Not thread-safe; the recorder guards it.
class MetricHistoryStore {
 public:
  /// The file never grows past this.
  static constexpr std::int64_t kMaxFileBytes = 64LL * 1024 * 1024;

  MetricHistoryStore() = default;
  ~MetricHistoryStore();
  MetricHistoryStore(const MetricHistoryStore&) = delete;
  MetricHistoryStore& operator=(const MetricHistoryStore&) = delete;

  [[nodiscard]] StoreStatus Open(const std::wstring& path);
  void Close();
  [[nodiscard]] bool is_open() const { return db_ != nullptr; }
  /// Text of the last failure, for the log and Diagnostics.
  [[nodiscard]] const std::string& last_error() const { return last_error_; }

  /// Adds a minute; one that exists already is kept.
  [[nodiscard]] StoreStatus Write(const MinuteRecord& record);
  /// Names the user of a sign-in once Windows has told it.
  [[nodiscard]] StoreStatus SetOwner(std::int64_t sign_in,
                                     const std::string& owner_sid);
  /// Removes minutes before `minute_utc` and what only they used.
  [[nodiscard]] StoreStatus PurgeBefore(std::int64_t minute_utc);

  /// First number not used by a sign-in yet.
  [[nodiscard]] std::int64_t NextSignIn();
  [[nodiscard]] HistoryExtent Extent();
  /// Minutes from `from` up to and including `to`, in at most `max_points`.
  [[nodiscard]] HistoryRange Read(std::int64_t from, std::int64_t to,
                                  std::uint32_t max_points);
  /// Apps of `minute_utc`. Those of other users than `viewer_sid`, and those
  /// whose user is unknown, are only summed up.
  [[nodiscard]] AppsOfMinute ReadApps(std::int64_t minute_utc,
                                      const std::string& viewer_sid);

 private:
  [[nodiscard]] StoreStatus Execute(const char* sql);
  [[nodiscard]] StoreStatus Fail(int code);
  [[nodiscard]] std::int64_t AppId(const MinuteApp& app, int* code);

  sqlite3* db_ = nullptr;
  std::string last_error_;
};

}  // namespace pulse
