#pragma once

#include <array>
#include <cstdint>
#include <string>
#include <vector>

namespace pulse {

/// A driver or another part of the kernel that was loaded at the crash.
struct DumpModule {
  /// As the dump names it: "samplegpu.sys" or
  /// "\SystemRoot\system32\ntoskrnl.exe".
  std::string image_name;
  std::uint64_t base = 0;
  std::uint32_t size = 0;
};

/// What a kernel dump file (C:\Windows\Minidump\*.dmp, C:\Windows\MEMORY.DMP)
/// says about a blue screen, before anything is explained.
struct KernelDump {
  std::uint32_t stop_code = 0;
  std::array<std::uint64_t, 4> parameters{};
  /// 0 when the dump does not say.
  std::int64_t crash_unix_ms = 0;
  std::uint32_t uptime_seconds = 0;
  std::uint32_t windows_build = 0;
  std::uint32_t processor_count = 0;
  std::vector<DumpModule> modules;
  /// Drivers that were unloaded before the crash.
  std::vector<std::string> unloaded_modules;
  /// The saved part of the stack, from its top.
  std::vector<std::uint64_t> stack;
};

}  // namespace pulse
