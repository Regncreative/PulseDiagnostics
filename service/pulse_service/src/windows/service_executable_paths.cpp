#include "windows/service_executable_paths.hpp"

#include "windows/wevt_helpers.hpp"

#define WIN32_LEAN_AND_MEAN
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <Windows.h>
#include <winsvc.h>

#include <algorithm>
#include <cwctype>
#include <vector>

namespace pulse {
namespace {

constexpr wchar_t kExecutableExtension[] = L".exe";

std::wstring ExpandEnvironment(const std::wstring& value) {
  const DWORD needed = ExpandEnvironmentStringsW(value.c_str(), nullptr, 0);
  if (needed == 0) return value;
  std::wstring out(needed, L'\0');
  const DWORD written =
      ExpandEnvironmentStringsW(value.c_str(), out.data(), needed);
  if (written == 0 || written > needed) return value;
  out.resize(written - 1);  // without the terminating null
  return out;
}

class ServiceHandle {
 public:
  explicit ServiceHandle(SC_HANDLE handle) : handle_(handle) {}
  ~ServiceHandle() {
    if (handle_ != nullptr) CloseServiceHandle(handle_);
  }
  ServiceHandle(const ServiceHandle&) = delete;
  ServiceHandle& operator=(const ServiceHandle&) = delete;
  [[nodiscard]] SC_HANDLE get() const { return handle_; }
  explicit operator bool() const { return handle_ != nullptr; }

 private:
  SC_HANDLE handle_;
};

std::wstring RegisteredCommandLine(SC_HANDLE manager, const wchar_t* name) {
  const ServiceHandle service(OpenServiceW(manager, name, SERVICE_QUERY_CONFIG));
  if (!service) return {};
  DWORD needed = 0;
  if (QueryServiceConfigW(service.get(), nullptr, 0, &needed) ||
      GetLastError() != ERROR_INSUFFICIENT_BUFFER) {
    return {};
  }
  std::vector<std::uint8_t> buffer(needed);
  auto* config = reinterpret_cast<QUERY_SERVICE_CONFIGW*>(buffer.data());
  if (!QueryServiceConfigW(service.get(), config, needed, &needed) ||
      config->lpBinaryPathName == nullptr) {
    return {};
  }
  return config->lpBinaryPathName;
}

}  // namespace

std::wstring ExecutableOfServiceCommandLine(const std::wstring& command_line) {
  const std::wstring line = ExpandEnvironment(command_line);
  const std::size_t start = line.find_first_not_of(L" \t");
  if (start == std::wstring::npos) return {};

  if (line[start] == L'"') {
    const std::size_t end = line.find(L'"', start + 1);
    if (end == std::wstring::npos) return {};
    return line.substr(start + 1, end - start - 1);
  }

  std::wstring lower = line;
  std::transform(lower.begin(), lower.end(), lower.begin(), std::towlower);
  const std::size_t extension = lower.find(kExecutableExtension, start);
  if (extension == std::wstring::npos) return {};
  const std::size_t length = std::size(kExecutableExtension) - 1;
  return line.substr(start, extension + length - start);
}

std::unordered_map<std::uint32_t, std::string> RunningServiceExecutablePaths() {
  std::unordered_map<std::uint32_t, std::string> paths;
  const ServiceHandle manager(OpenSCManagerW(
      nullptr, nullptr, SC_MANAGER_CONNECT | SC_MANAGER_ENUMERATE_SERVICE));
  if (!manager) return paths;

  DWORD needed = 0;
  DWORD count = 0;
  DWORD resume = 0;
  if (EnumServicesStatusExW(manager.get(), SC_ENUM_PROCESS_INFO, SERVICE_WIN32,
                            SERVICE_ACTIVE, nullptr, 0, &needed, &count,
                            &resume, nullptr) ||
      GetLastError() != ERROR_MORE_DATA) {
    return paths;
  }
  // A service that starts between the two calls makes the second one return
  // ERROR_MORE_DATA with the entries that fit, which is good enough here.
  std::vector<std::uint8_t> buffer(needed);
  resume = 0;
  if (!EnumServicesStatusExW(manager.get(), SC_ENUM_PROCESS_INFO, SERVICE_WIN32,
                             SERVICE_ACTIVE, buffer.data(), needed, &needed,
                             &count, &resume, nullptr) &&
      GetLastError() != ERROR_MORE_DATA) {
    return paths;
  }

  const auto* rows =
      reinterpret_cast<const ENUM_SERVICE_STATUS_PROCESSW*>(buffer.data());
  for (DWORD i = 0; i < count; ++i) {
    const DWORD pid = rows[i].ServiceStatusProcess.dwProcessId;
    if (pid == 0 || paths.contains(pid)) continue;
    const std::wstring path = ExecutableOfServiceCommandLine(
        RegisteredCommandLine(manager.get(), rows[i].lpServiceName));
    if (!path.empty()) paths.emplace(pid, wevt::WideToUtf8(path));
  }
  return paths;
}

}  // namespace pulse
