#pragma once

#include "models/kernel_dump.hpp"
#include "pulse_wire.hpp"

#include <functional>
#include <string>
#include <string_view>

namespace pulse {

/// Who made the driver with this file name, or "" when that is not known.
using DriverCompanyLookup = std::function<std::string(const std::string&)>;

/// "\SystemRoot\system32\ntoskrnl.exe" → "ntoskrnl.exe". Empty when what is
/// left cannot be a file name: the text comes from a file that anyone may have
/// written.
[[nodiscard]] std::string DumpModuleFileName(std::string_view image_name);

/// Explains the stop code of a kernel dump and finds the first suspect
/// (ADR-019). The drivers whose code addresses are on the crash stack are
/// marked with their order; the first one that is not from Microsoft is the
/// suspect, never the cause: without symbols the stack cannot be followed, and
/// it also holds addresses that earlier calls left behind. The app puts
/// suspects into words, because it also compares files.
[[nodiscard]] ipc::CrashDump ExplainKernelDump(
    const KernelDump& dump, const DriverCompanyLookup& company_of);

}  // namespace pulse
