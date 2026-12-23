#pragma once

#include "metrics/metric_sample.hpp"
#include "metrics/minute_aggregator.hpp"
#include "metrics/sign_in_tracker.hpp"
#include "pulse_wire.hpp"
#include "storage/metric_history_store.hpp"

#include <atomic>
#include <condition_variable>
#include <cstdint>
#include <deque>
#include <functional>
#include <mutex>
#include <string>
#include <thread>

namespace pulse {

/// Keeps a week of what the PC and its apps used (ADR-018 A2 to A7).
///
/// Samples come in through Add; a thread of its own writes one record a
/// minute, looks up who signed in, removes what is older than a week, and
/// tries again when the file cannot be written. Live values never wait for it.
class MetricRecorder {
 public:
  static constexpr std::uint32_t kRetentionDays = 7;

  struct Options {
    /// Folder of the history, for this service alone. Empty: never record.
    std::wstring folder;
    /// User of a Windows session, empty while unknown (SessionUserSid).
    std::function<std::string(std::uint32_t session_id)> session_user;
    /// recording() may have changed.
    std::function<void()> on_changed;
  };

  explicit MetricRecorder(Options options);
  ~MetricRecorder();
  MetricRecorder(const MetricRecorder&) = delete;
  MetricRecorder& operator=(const MetricRecorder&) = delete;

  void Start();
  /// Writes the unfinished minute and ends the thread.
  void Stop();

  /// Is it worth taking samples: turned on, and the file can be written.
  [[nodiscard]] bool recording() const { return recording_; }
  void Add(const MetricSample& sample);

  void OnSignedIn(std::uint32_t session_id);
  void OnSignedOut(std::uint32_t session_id);

  [[nodiscard]] ipc::MetricRecording Status();
  /// Turns recording on or off for the whole PC and, if asked, deletes
  /// everything recorded so far.
  [[nodiscard]] ipc::MetricRecording Set(bool enabled, bool delete_history);

  [[nodiscard]] HistoryRange Read(std::int64_t from_minute,
                                  std::int64_t to_minute,
                                  std::uint32_t max_points);
  [[nodiscard]] HistoryExtent Extent();
  [[nodiscard]] AppsOfMinute ReadApps(std::int64_t minute_utc,
                                      const std::string& viewer_sid);

 private:
  void Run();
  /// Asks Windows for the users of new sign-ins. That may take a while (a
  /// domain controller), so nothing is locked meanwhile.
  void FindOwners();
  void UpdateRecording();
  [[nodiscard]] std::wstring PathOf(const wchar_t* file) const;

  /// The following need `store_mu_`.
  void Open();
  /// The setting is read with the first attempt to open the file.
  void OpenIfNeverTried();
  void WriteQueued();
  void PurgeIfDue();
  [[nodiscard]] bool DeleteFiles();
  [[nodiscard]] bool SaveSetting(bool enabled);
  void SetProblem(ipc::RecordingProblem problem, std::string detail);
  /// Stops recording until the next attempt. What is recorded stays readable.
  void Pause(ipc::RecordingProblem problem, const std::string& detail);
  /// Forgets samples that belong to what was recorded before.
  void StartOver();
  [[nodiscard]] ipc::MetricRecording StatusLocked();

  const Options options_;

  /// Collects samples. Never held while writing. Taken after `store_mu_` when
  /// both are needed.
  std::mutex samples_mu_;
  MinuteAggregator minutes_;
  SignInTracker sign_ins_;
  std::deque<MinuteRecord> queue_;

  std::mutex store_mu_;
  MetricHistoryStore store_;
  bool folder_ready_ = false;
  bool enabled_ = true;
  bool paused_ = true;
  ipc::RecordingProblem problem_ = ipc::RecordingProblem::None;
  std::string problem_detail_;
  std::int64_t problem_since_unix_ms_ = 0;
  std::uint64_t next_attempt_tick_ms_ = 0;
  std::uint64_t next_purge_tick_ms_ = 0;

  std::atomic<bool> recording_{false};

  std::mutex wake_mu_;
  std::condition_variable wake_;
  bool woken_ = false;
  bool stopping_ = false;
  std::thread thread_;
};

}  // namespace pulse
