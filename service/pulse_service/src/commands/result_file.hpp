#pragma once

#include "pulse_wire.hpp"

#include <fstream>
#include <string>

namespace pulse {

/// Exit codes of the one-shot commands the app runs (--read-evtx,
/// --read-dump). The app knows them by number.
enum ReadCommandExitCode : int {
  kReadCommandOk = 0,
  kReadCommandUsage = 2,
  kReadCommandReadFailed = 3,
  kReadCommandWriteFailed = 4,
};

/// Writes a line to the stderr the app reads.
void WriteCommandError(const std::string& message);

/// The file a one-shot command answers in: wire frames, one per envelope.
/// Written next to its target and renamed at the end, so a failed run never
/// leaves a half-written file the app could mistake for a result.
class ResultFile {
 public:
  explicit ResultFile(std::wstring path);
  ~ResultFile();
  ResultFile(const ResultFile&) = delete;
  ResultFile& operator=(const ResultFile&) = delete;

  /// False when the envelope is too large for a frame or the disk refuses it;
  /// writable() tells which.
  bool Append(const ipc::Envelope& envelope);
  [[nodiscard]] bool writable() const { return static_cast<bool>(out_); }

  /// Puts the result in place. On failure writes the reason to stderr.
  [[nodiscard]] bool Commit();

 private:
  std::wstring path_;
  std::wstring partial_path_;
  std::ofstream out_;
  bool committed_ = false;
};

}  // namespace pulse
