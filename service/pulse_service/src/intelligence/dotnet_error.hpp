#pragma once

#include <cstdint>
#include <optional>
#include <string>
#include <string_view>
#include <vector>

namespace pulse {

/// .NET writes the error that ended an app about a tenth of a second before
/// Windows writes the crash itself (measured). Creating a dump file can delay
/// the second event, so the window is wider.
inline constexpr std::int64_t kDotNetErrorWindowMs = 60 * 1000;

/// What a ".NET Runtime" 1026 event says about the error that ended an app.
struct DotNetError {
  std::string app_name;        // "Tool.exe"
  std::string exception_type;  // "System.IO.FileNotFoundException"
  /// The app's process; nullopt on Windows builds that do not record it.
  std::optional<std::uint32_t> process_id;
  std::int64_t timestamp_unix_ms = 0;
};

/// Reads a ".NET Runtime" 1026 event; nullopt when it names no exception
/// type, for example after an error outside .NET code. The error's own message
/// is left out: it can hold file names and other personal data.
[[nodiscard]] std::optional<DotNetError> ParseDotNetError(
    std::string_view event_xml, std::optional<std::uint32_t> process_id,
    std::int64_t timestamp_unix_ms);

/// The last error of this app and process at most kDotNetErrorWindowMs before
/// the crash; nullptr without one.
[[nodiscard]] const DotNetError* FindDotNetError(
    const std::vector<DotNetError>& errors, std::string_view app_name,
    std::optional<std::uint32_t> process_id, std::int64_t crash_unix_ms);

}  // namespace pulse
