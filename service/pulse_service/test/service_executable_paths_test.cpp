// The icon and path of a service that Windows does not let Pulse open come
// from its registered command line, which is written in several forms.

#include "windows/service_executable_paths.hpp"

#include <cstdlib>
#include <iostream>

#define WIN32_LEAN_AND_MEAN
#include <Windows.h>

// CI builds Release, where assert() is compiled out; fail loudly instead.
#define CHECK(condition)                                                  \
  do {                                                                    \
    if (!(condition)) {                                                   \
      std::cerr << __FILE__ << ":" << __LINE__ << " CHECK failed: "       \
                << #condition << "\n";                                    \
      std::exit(1);                                                       \
    }                                                                     \
  } while (false)

int main() {
  using pulse::ExecutableOfServiceCommandLine;

  CHECK(ExecutableOfServiceCommandLine(
            L"\"C:\\Program Files\\Sample\\agent.exe\" --service") ==
        L"C:\\Program Files\\Sample\\agent.exe");
  CHECK(ExecutableOfServiceCommandLine(
            L"C:\\Program Files\\Sample\\Agent.EXE -k group") ==
        L"C:\\Program Files\\Sample\\Agent.EXE");
  CHECK(ExecutableOfServiceCommandLine(L"  C:\\Sample\\agent.exe") ==
        L"C:\\Sample\\agent.exe");

  SetEnvironmentVariableW(L"PULSE_TEST_ROOT", L"C:\\Sample");
  CHECK(ExecutableOfServiceCommandLine(L"%PULSE_TEST_ROOT%\\agent.exe /run") ==
        L"C:\\Sample\\agent.exe");

  CHECK(ExecutableOfServiceCommandLine(L"").empty());
  CHECK(ExecutableOfServiceCommandLine(L"   ").empty());
  CHECK(ExecutableOfServiceCommandLine(L"\"C:\\Sample\\agent.exe").empty());
  CHECK(ExecutableOfServiceCommandLine(L"\\Driver\\Sample").empty());

  // Any Windows PC runs services, and every path found names a program.
  const auto paths = pulse::RunningServiceExecutablePaths();
  CHECK(!paths.empty());
  for (const auto& [pid, path] : paths) {
    CHECK(pid != 0);
    CHECK(path.size() > 4);
  }

  std::cout << "service_executable_paths_tests passed\n";
  return 0;
}
