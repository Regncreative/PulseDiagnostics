#pragma once

#include <cstdint>
#include <string>
#include <unordered_map>

namespace pulse {

/// The program in a service's registered command line, without quotes and
/// arguments and with environment variables expanded. A path with spaces that
/// is not quoted is read up to its first ".exe". Empty when no program is
/// found.
[[nodiscard]] std::wstring ExecutableOfServiceCommandLine(
    const std::wstring& command_line);

/// Program path (UTF-8) of every running service with a process of its own or
/// a shared one, by process ID (EnumServicesStatusExW / QueryServiceConfigW).
///
/// Windows does not let LocalService open many service processes, so their
/// path cannot be read from the process; the service registration names it.
/// Empty when the service manager cannot be read.
[[nodiscard]] std::unordered_map<std::uint32_t, std::string>
RunningServiceExecutablePaths();

}  // namespace pulse
