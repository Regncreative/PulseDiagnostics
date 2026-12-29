#include "commands/result_file.hpp"

#include "windows/wevt_helpers.hpp"

#include <cstdint>
#include <utility>
#include <vector>

#define WIN32_LEAN_AND_MEAN
#include <Windows.h>

namespace pulse {

// PulseService.exe is started without a console, so write to the inherited
// stderr handle directly instead of relying on the CRT streams.
void WriteCommandError(const std::string& message) {
  const HANDLE err = GetStdHandle(STD_ERROR_HANDLE);
  if (err == nullptr || err == INVALID_HANDLE_VALUE) {
    return;
  }
  const std::string line = message + "\n";
  DWORD written = 0;
  WriteFile(err, line.data(), static_cast<DWORD>(line.size()), &written,
            nullptr);
}

ResultFile::ResultFile(std::wstring path)
    : path_(std::move(path)),
      partial_path_(path_ + L".partial"),
      out_(partial_path_, std::ios::binary | std::ios::trunc) {}

ResultFile::~ResultFile() {
  if (!committed_) {
    out_.close();
    DeleteFileW(partial_path_.c_str());
  }
}

bool ResultFile::Append(const ipc::Envelope& envelope) {
  std::vector<std::uint8_t> payload;
  std::vector<std::uint8_t> frame;
  if (!ipc::EncodeEnvelope(envelope, &payload) ||
      !ipc::EncodeFrame(payload, &frame)) {
    return false;
  }
  out_.write(reinterpret_cast<const char*>(frame.data()),
             static_cast<std::streamsize>(frame.size()));
  return writable();
}

bool ResultFile::Commit() {
  out_.close();
  if (!out_) {
    WriteCommandError("Could not write the result file");
    return false;
  }
  if (!MoveFileExW(partial_path_.c_str(), path_.c_str(),
                   MOVEFILE_REPLACE_EXISTING)) {
    WriteCommandError("Could not write the result file: " +
                      wevt::FormatWin32Error(GetLastError()));
    return false;
  }
  committed_ = true;
  return true;
}

}  // namespace pulse
