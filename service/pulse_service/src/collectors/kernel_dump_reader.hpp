#pragma once

#include "collectors/event_log_collector.hpp"
#include "models/kernel_dump.hpp"

#include <string>

namespace pulse {

/// Reads a kernel dump with the debugger engine that is part of Windows
/// (System32\dbgeng.dll, ADR-019). Read-only and offline: the engine gets no
/// symbol path, may not use network paths, and the copy in Windows comes
/// without a symbol server.
///
/// Loads the engine into this process, so it is called only by the one-shot
/// command, never by the running service.
[[nodiscard]] CollectResult<KernelDump> ReadKernelDump(
    const std::wstring& path);

}  // namespace pulse
