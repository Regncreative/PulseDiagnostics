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

/// What the firmware told Windows about the PC (SMBIOS). Only what can explain
/// a crash: serial numbers are never taken from the file.
struct DumpHardware {
  std::string bios_version;
  /// As the firmware writes it: month/day/year.
  std::string bios_date;
  /// Of the module that runs furthest above its rated speed.
  std::string memory_type;
  std::uint32_t memory_speed_mts = 0;
  std::uint32_t memory_rated_speed_mts = 0;

  /// By how much the memory ran faster than rated; 0 when it did not or when a
  /// speed is not known.
  [[nodiscard]] std::uint32_t MemoryAboveRatedMts() const {
    return memory_rated_speed_mts != 0 &&
                   memory_speed_mts > memory_rated_speed_mts
               ? memory_speed_mts - memory_rated_speed_mts
               : 0;
  }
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
  /// Empty in most small dumps.
  DumpHardware hardware;
};

}  // namespace pulse
