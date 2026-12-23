#include "metrics/metric_recorder.hpp"

#include "logging/logger.hpp"
#include "windows/protected_folder.hpp"

#define WIN32_LEAN_AND_MEAN
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <Windows.h>

#include <chrono>
#include <filesystem>
#include <fstream>
#include <optional>
#include <system_error>
#include <utility>

namespace pulse {
namespace {

constexpr wchar_t kHistoryFile[] = L"metrics.db";
constexpr wchar_t kDamagedFile[] = L"metrics-damaged.db";
/// Files SQLite keeps beside a database in WAL mode.
constexpr const wchar_t* kCompanionSuffixes[] = {L"-wal", L"-shm"};
/// Its presence means that the user turned recording off.
constexpr wchar_t kOffMarkerFile[] = L"recording.off";

constexpr std::int64_t kMinutesPerDay = 24 * 60;
constexpr std::int64_t kMillisecondsPerMinute = 60'000;
constexpr std::uint64_t kRetryIntervalMs = 10 * 60'000;
constexpr std::uint64_t kPurgeIntervalMs = 60 * 60'000;
/// The writer also looks for new owners when no minute arrives.
constexpr std::chrono::minutes kWriterInterval{1};
/// Minutes that wait while the file is busy; the oldest are dropped.
constexpr std::size_t kMaxQueuedMinutes = 60;

std::int64_t NowUnixMs() {
  using namespace std::chrono;
  return duration_cast<milliseconds>(system_clock::now().time_since_epoch())
      .count();
}

/// False when the file is still there.
[[nodiscard]] bool Remove(const std::filesystem::path& path) {
  std::error_code error;
  std::filesystem::remove(path, error);
  if (!error) return true;
  Logger::Instance().Warn("MetricRecorder",
                          "Could not delete " + path.filename().string() +
                              ": " + error.message());
  return false;
}

}  // namespace

MetricRecorder::MetricRecorder(Options options)
    : options_(std::move(options)) {}

MetricRecorder::~MetricRecorder() { Stop(); }

std::wstring MetricRecorder::PathOf(const wchar_t* file) const {
  return options_.folder + L"\\" + file;
}

void MetricRecorder::Start() {
  if (thread_.joinable() || options_.folder.empty()) return;
  stopping_ = false;
  thread_ = std::thread([this] { Run(); });
}

void MetricRecorder::Stop() {
  if (!thread_.joinable()) return;
  {
    std::lock_guard lock(wake_mu_);
    stopping_ = true;
  }
  wake_.notify_all();
  thread_.join();

  std::lock_guard store_lock(store_mu_);
  {
    std::lock_guard lock(samples_mu_);
    if (auto minute = minutes_.Finish()) queue_.push_back(std::move(*minute));
  }
  WriteQueued();
  recording_ = false;
  store_.Close();
}

void MetricRecorder::Run() {
  for (;;) {
    {
      std::lock_guard lock(store_mu_);
      if (paused_ && GetTickCount64() >= next_attempt_tick_ms_) Open();
      WriteQueued();
      PurgeIfDue();
    }
    UpdateRecording();
    FindOwners();

    std::unique_lock lock(wake_mu_);
    wake_.wait_for(lock, kWriterInterval,
                   [this] { return woken_ || stopping_; });
    if (stopping_) return;
    woken_ = false;
  }
}

void MetricRecorder::UpdateRecording() {
  {
    std::lock_guard lock(store_mu_);
    const bool now = enabled_ && store_.is_open() && !paused_;
    if (recording_.exchange(now) == now) return;
    StartOver();
  }
  options_.on_changed();
}

void MetricRecorder::StartOver() {
  const std::int64_t next_sign_in = store_.NextSignIn();
  std::lock_guard lock(samples_mu_);
  minutes_.Reset();
  queue_.clear();
  sign_ins_.Reset(next_sign_in);
}

void MetricRecorder::OpenIfNeverTried() {
  if (next_attempt_tick_ms_ == 0 && !options_.folder.empty()) Open();
}

void MetricRecorder::Open() {
  next_attempt_tick_ms_ = GetTickCount64() + kRetryIntervalMs;
  next_purge_tick_ms_ = 0;
  if (store_.is_open()) {
    // Paused by a failed write; the next one shows whether it is over.
    paused_ = false;
    return;
  }

  std::string error;
  folder_ready_ = EnsureProtectedFolder(options_.folder, &error);
  if (!folder_ready_) {
    Pause(ipc::RecordingProblem::FolderNotClosed, error);
    return;
  }
  std::error_code ignored;
  enabled_ = !std::filesystem::exists(PathOf(kOffMarkerFile), ignored);
  const std::wstring path = PathOf(kHistoryFile);
  // Turned off and nothing to show: do not create a file.
  if (!enabled_ && !std::filesystem::exists(path, ignored)) return;

  StoreStatus status = store_.Open(path);
  const bool damaged = status == StoreStatus::Damaged;
  if (damaged) {
    const std::string reason = store_.last_error();
    Logger::Instance().Error("MetricRecorder",
                             "The history is damaged, starting a new one: " +
                                 reason);
    (void)Remove(PathOf(kDamagedFile));
    std::error_code rename_error;
    std::filesystem::rename(path, PathOf(kDamagedFile), rename_error);
    if (rename_error) {
      Logger::Instance().Error("MetricRecorder",
                               "The damaged history was not renamed: " +
                                   rename_error.message());
    }
    for (const wchar_t* suffix : kCompanionSuffixes) {
      (void)Remove(path + suffix);
    }
    status = store_.Open(path);
    if (status == StoreStatus::Ok) {
      SetProblem(ipc::RecordingProblem::OlderDamaged, reason);
    }
  }
  if (status != StoreStatus::Ok) {
    Pause(status == StoreStatus::Unavailable
              ? ipc::RecordingProblem::Unavailable
              : ipc::RecordingProblem::CannotWrite,
          store_.last_error());
    return;
  }

  paused_ = false;
  if (!damaged) SetProblem(ipc::RecordingProblem::None, {});
  StartOver();
  Logger::Instance().Info("MetricRecorder",
                          enabled_ ? "Recording" : "Recording is turned off");
}

void MetricRecorder::SetProblem(ipc::RecordingProblem problem,
                                std::string detail) {
  if (problem == ipc::RecordingProblem::None) {
    problem_since_unix_ms_ = 0;
  } else if (problem_ != problem) {
    problem_since_unix_ms_ = NowUnixMs();
  }
  problem_ = problem;
  problem_detail_ = std::move(detail);
}

void MetricRecorder::Pause(ipc::RecordingProblem problem,
                           const std::string& detail) {
  if (problem_ != problem || problem_detail_ != detail) {
    Logger::Instance().Error("MetricRecorder", "Recording paused: " + detail);
  }
  SetProblem(problem, detail);
  paused_ = true;
  next_attempt_tick_ms_ = GetTickCount64() + kRetryIntervalMs;
}

void MetricRecorder::Add(const MetricSample& sample) {
  if (!recording_) return;
  {
    std::lock_guard lock(samples_mu_);
    const std::vector<std::int64_t> sign_ins =
        sign_ins_.Assign(sample.processes);
    auto minute = minutes_.Add(sample, sign_ins, GetTickCount64());
    if (!minute) return;
    queue_.push_back(std::move(*minute));
    if (queue_.size() > kMaxQueuedMinutes) queue_.pop_front();
  }
  {
    std::lock_guard lock(wake_mu_);
    woken_ = true;
  }
  wake_.notify_all();
}

void MetricRecorder::WriteQueued() {
  while (store_.is_open() && !paused_) {
    std::optional<MinuteRecord> minute;
    {
      std::lock_guard lock(samples_mu_);
      if (queue_.empty()) return;
      minute = std::move(queue_.front());
      queue_.pop_front();
    }
    const StoreStatus status = store_.Write(*minute);
    if (status == StoreStatus::Ok) {
      if (problem_ == ipc::RecordingProblem::CannotWrite) {
        SetProblem(ipc::RecordingProblem::None, {});
      }
      continue;
    }
    Pause(ipc::RecordingProblem::CannotWrite, store_.last_error());
    if (status == StoreStatus::Damaged) {
      // Opening finds the damage as well and starts a new file.
      store_.Close();
      Open();
    }
  }
}

void MetricRecorder::FindOwners() {
  std::vector<SignInTracker::Unowned> unowned;
  {
    std::lock_guard lock(samples_mu_);
    unowned = sign_ins_.WithoutOwner();
  }
  for (const SignInTracker::Unowned& entry : unowned) {
    const std::string user = options_.session_user(entry.session_id);
    if (user.empty()) continue;
    std::lock_guard store_lock(store_mu_);
    std::lock_guard lock(samples_mu_);
    if (!store_.is_open() || !sign_ins_.IsRunning(entry)) continue;
    if (store_.SetOwner(entry.sign_in, user) == StoreStatus::Ok) {
      sign_ins_.SetOwned(entry);
    } else {
      Logger::Instance().Warn(
          "MetricRecorder",
          "The user of a sign-in was not saved: " + store_.last_error());
    }
  }
}

void MetricRecorder::PurgeIfDue() {
  const std::uint64_t now = GetTickCount64();
  if (!store_.is_open() || now < next_purge_tick_ms_) return;
  next_purge_tick_ms_ = now + kPurgeIntervalMs;
  const std::int64_t oldest_kept =
      NowUnixMs() / kMillisecondsPerMinute - kRetentionDays * kMinutesPerDay;
  if (store_.PurgeBefore(oldest_kept) != StoreStatus::Ok) {
    Logger::Instance().Warn("MetricRecorder",
                            "Old minutes not removed: " + store_.last_error());
  }

  // A damaged history is kept no longer than an intact one.
  std::error_code error;
  const std::filesystem::path damaged = PathOf(kDamagedFile);
  const auto written = std::filesystem::last_write_time(damaged, error);
  if (!error && std::filesystem::file_time_type::clock::now() - written >
                    std::chrono::days(kRetentionDays)) {
    (void)Remove(damaged);
  }
}

bool MetricRecorder::DeleteFiles() {
  store_.Close();
  const std::wstring path = PathOf(kHistoryFile);
  bool deleted = Remove(path);
  for (const wchar_t* suffix : kCompanionSuffixes) {
    deleted = Remove(path + suffix) && deleted;
  }
  return Remove(PathOf(kDamagedFile)) && deleted;
}

void MetricRecorder::OnSignedIn(std::uint32_t session_id) {
  std::lock_guard lock(samples_mu_);
  sign_ins_.OnSignedIn(session_id);
}

void MetricRecorder::OnSignedOut(std::uint32_t session_id) {
  std::lock_guard lock(samples_mu_);
  sign_ins_.OnSignedOut(session_id);
}

ipc::MetricRecording MetricRecorder::StatusLocked() {
  ipc::MetricRecording out;
  out.enabled = enabled_ && !options_.folder.empty();
  out.retention_days = kRetentionDays;
  out.problem = problem_;
  out.problem_detail = problem_detail_;
  out.problem_since_unix_ms = problem_since_unix_ms_;
  if (const auto oldest = store_.Extent().oldest_minute_utc) {
    out.oldest_unix_ms = *oldest * kMillisecondsPerMinute;
  }
  const std::wstring path = PathOf(kHistoryFile);
  for (const std::wstring& file :
       {path, path + kCompanionSuffixes[0], PathOf(kDamagedFile)}) {
    std::error_code error;
    const auto bytes = std::filesystem::file_size(file, error);
    if (!error) out.file_bytes += bytes;
  }
  return out;
}

ipc::MetricRecording MetricRecorder::Status() {
  std::lock_guard lock(store_mu_);
  OpenIfNeverTried();
  return StatusLocked();
}

ipc::MetricRecording MetricRecorder::Set(bool enabled, bool delete_history) {
  if (options_.folder.empty()) return Status();
  ipc::MetricRecording status;
  {
    std::lock_guard lock(store_mu_);
    if (!folder_ready_) Open();
    if (folder_ready_) {
      const bool saved = SaveSetting(enabled);
      if (saved) enabled_ = enabled;
      const bool deleted = !delete_history || DeleteFiles();
      if (delete_history) {
        Logger::Instance().Info("MetricRecorder",
                                "A user deletes the history");
      }
      if (!store_.is_open()) Open();
      if (!saved) {
        SetProblem(ipc::RecordingProblem::CannotWrite,
                   "The setting could not be saved");
      } else if (!deleted) {
        SetProblem(ipc::RecordingProblem::CannotWrite,
                   "The history could not be deleted");
      }
    }
    status = StatusLocked();
  }
  UpdateRecording();
  return status;
}

bool MetricRecorder::SaveSetting(bool enabled) {
  const std::filesystem::path marker = PathOf(kOffMarkerFile);
  if (enabled) return Remove(marker);
  return std::ofstream(marker).is_open();
}

HistoryRange MetricRecorder::Read(std::int64_t from_minute,
                                  std::int64_t to_minute,
                                  std::uint32_t max_points) {
  std::lock_guard lock(store_mu_);
  OpenIfNeverTried();
  return store_.Read(from_minute, to_minute, max_points);
}

HistoryExtent MetricRecorder::Extent() {
  std::lock_guard lock(store_mu_);
  return store_.Extent();
}

AppsOfMinute MetricRecorder::ReadApps(std::int64_t minute_utc,
                                      const std::string& viewer_sid) {
  std::lock_guard lock(store_mu_);
  return store_.ReadApps(minute_utc, viewer_sid);
}

}  // namespace pulse
