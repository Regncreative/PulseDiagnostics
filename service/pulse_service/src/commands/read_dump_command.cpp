#include "commands/read_dump_command.hpp"

#include "collectors/kernel_dump_reader.hpp"
#include "commands/result_file.hpp"
#include "intelligence/crash_dump_explainer.hpp"
#include "windows/installed_driver_files.hpp"

namespace pulse {

int RunReadDumpCommand(const std::wstring& input_path,
                       const std::wstring& output_path) {
  if (input_path.empty() || output_path.empty()) {
    WriteCommandError(
        "Usage: PulseService.exe --read-dump <file.dmp> --out <file>");
    return kReadCommandUsage;
  }

  const auto dump = ReadKernelDump(input_path);
  if (!dump) {
    WriteCommandError(dump.error());
    return kReadCommandReadFailed;
  }

  InstalledDriverFiles installed;
  ipc::Envelope envelope;
  envelope.body = ExplainKernelDump(
      dump.value(),
      [&](const std::string& name) { return installed.CompanyOf(name); });

  ResultFile result(output_path);
  if (!result.Append(envelope)) {
    WriteCommandError("Could not write the result file");
    return kReadCommandWriteFailed;
  }
  return result.Commit() ? kReadCommandOk : kReadCommandWriteFailed;
}

}  // namespace pulse
