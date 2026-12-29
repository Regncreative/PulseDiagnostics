#pragma once

#include <string>

namespace pulse {

/// `PulseService.exe --read-dump <file.dmp> --out <result.bin>` (ADR-019)
///
/// Runs as the calling user (no service, no pipe, no elevation): the Pulse app
/// starts it to open the dump file of a blue screen, also one copied from
/// another PC. Writes one wire frame, Envelope{CrashDump}, to `out`.
///
/// Returns 0 on success. On failure writes the reason to stderr, returns a
/// ReadCommandExitCode and leaves no output file behind.
int RunReadDumpCommand(const std::wstring& input_path,
                       const std::wstring& output_path);

}  // namespace pulse
