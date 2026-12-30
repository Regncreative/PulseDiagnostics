#include "collectors/kernel_dump_reader.hpp"

#include "collectors/dump_hardware.hpp"
#include "windows/wevt_helpers.hpp"

#include <cstddef>
#include <cstdio>
#include <optional>
#include <utility>
#include <vector>

#define WIN32_LEAN_AND_MEAN
#include <Windows.h>
#include <DbgEng.h>
#include <DbgHelp.h>
#include <wrl/client.h>

namespace pulse {
namespace {

using Microsoft::WRL::ComPtr;
using DebugCreateFunction = HRESULT(STDAPICALLTYPE*)(REFIID, PVOID*);

// Opening a dump is local work; a small dump takes about 50 ms.
constexpr ULONG kOpenTimeoutMs = 60000;

// A small dump keeps at most the top 16 KB of the stack
// (learn.microsoft.com/windows-hardware/drivers/debugger/small-memory-dump).
constexpr std::size_t kMaxStackBytes = 16 * 1024;

constexpr ULONG kMaxImageName = 1024;

// Variables that would give the engine symbol folders, possibly on a server,
// or extensions to load.
constexpr const wchar_t* kDebuggerVariables[] = {
    L"_NT_SYMBOL_PATH", L"_NT_ALT_SYMBOL_PATH", L"_NT_EXECUTABLE_IMAGE_PATH",
    L"_NT_SOURCE_PATH", L"_NT_DEBUGGER_EXTENSION_PATH"};

constexpr ULONG kEngineOptions =
    DEBUG_ENGOPT_DISALLOW_NETWORK_PATHS | DEBUG_ENGOPT_DISALLOW_SHELL_COMMANDS;

constexpr ULONG kSymbolOptions =
    SYMOPT_DEFERRED_LOADS | SYMOPT_FAIL_CRITICAL_ERRORS |
    SYMOPT_IGNORE_NT_SYMPATH | SYMOPT_IGNORE_IMAGEDIR |
    SYMOPT_NO_IMAGE_SEARCH | SYMOPT_NO_PROMPTS;

CollectResult<KernelDump> Failure(const char* step, HRESULT result) {
  char code[16];
  std::snprintf(code, sizeof(code), "0x%08lX",
                static_cast<unsigned long>(result));
  return CollectResult<KernelDump>::Failure(std::string(step) + " (" + code +
                                            ")");
}

struct Engine {
  ComPtr<IDebugClient5> client;
  ComPtr<IDebugControl4> control;
  ComPtr<IDebugSymbols3> symbols;
  ComPtr<IDebugDataSpaces3> memory;
  ComPtr<IDebugRegisters> registers;

  ~Engine() {
    if (client) {
      client->EndSession(DEBUG_END_PASSIVE);
    }
  }
};

HRESULT CreateEngine(DebugCreateFunction create, Engine* engine) {
  HRESULT result =
      create(__uuidof(IDebugClient5),
             reinterpret_cast<void**>(engine->client.GetAddressOf()));
  if (SUCCEEDED(result)) result = engine->client.As(&engine->control);
  if (SUCCEEDED(result)) result = engine->client.As(&engine->symbols);
  if (SUCCEEDED(result)) result = engine->client.As(&engine->memory);
  if (SUCCEEDED(result)) result = engine->client.As(&engine->registers);
  if (SUCCEEDED(result)) {
    result = engine->control->AddEngineOptions(kEngineOptions);
  }
  if (SUCCEEDED(result)) {
    result = engine->symbols->SetSymbolOptions(kSymbolOptions);
  }
  if (SUCCEEDED(result)) result = engine->symbols->SetSymbolPathWide(L"");
  if (SUCCEEDED(result)) result = engine->symbols->SetImagePathWide(L"");
  return result;
}

std::string ImageName(IDebugSymbols3* symbols, ULONG index) {
  char name[kMaxImageName] = "";
  if (FAILED(symbols->GetModuleNames(index, 0, name, kMaxImageName, nullptr,
                                     nullptr, 0, nullptr, nullptr, 0,
                                     nullptr))) {
    return {};
  }
  return name;
}

void ReadModules(IDebugSymbols3* symbols, KernelDump* dump) {
  ULONG loaded = 0;
  ULONG unloaded = 0;
  if (FAILED(symbols->GetNumberModules(&loaded, &unloaded))) {
    return;
  }
  for (ULONG i = 0; i < loaded + unloaded; ++i) {
    std::string name = ImageName(symbols, i);
    if (name.empty()) {
      continue;
    }
    // Unloaded modules follow the loaded ones.
    if (i >= loaded) {
      dump->unloaded_modules.push_back(std::move(name));
      continue;
    }
    DEBUG_MODULE_PARAMETERS module{};
    if (SUCCEEDED(symbols->GetModuleParameters(1, nullptr, i, &module))) {
      dump->modules.push_back({std::move(name), module.Base, module.Size});
    }
  }
}

void ReadStack(const Engine& engine, KernelDump* dump) {
  ULONG64 at = 0;
  if (FAILED(engine.registers->GetStackOffset(&at))) {
    return;
  }
  const std::size_t pointer_size =
      engine.control->IsPointer64Bit() == S_OK ? 8 : 4;
  for (std::size_t read = 0; read < kMaxStackBytes; read += pointer_size) {
    ULONG64 value = 0;
    if (FAILED(engine.memory->ReadPointersVirtual(1, at + read, &value))) {
      break;
    }
    dump->stack.push_back(value);
  }
}

/// Windows adds blocks of data to the larger dumps, one of them the SMBIOS
/// table. Of every other block only the first 8 bytes are read.
void ReadHardware(IDebugDataSpaces3* memory, KernelDump* dump) {
  ULONG64 blocks = 0;
  if (FAILED(memory->StartEnumTagged(&blocks))) {
    return;  // a dump without such blocks
  }
  GUID id{};
  ULONG size = 0;
  while (memory->GetNextTagged(blocks, &id, &size) == S_OK) {
    std::uint8_t header[kFirmwareTableHeader]{};
    if (size <= sizeof(header) ||
        FAILED(memory->ReadTagged(&id, 0, header, sizeof(header), nullptr)) ||
        !LooksLikeFirmwareTable(header, size)) {
      continue;
    }
    std::vector<std::uint8_t> block(size);
    if (FAILED(memory->ReadTagged(&id, 0, block.data(), size, nullptr))) {
      continue;
    }
    if (auto hardware = ReadDumpHardware(block.data(), block.size())) {
      dump->hardware = std::move(*hardware);
      break;
    }
  }
  memory->EndEnumTagged(blocks);
}

}  // namespace

CollectResult<KernelDump> ReadKernelDump(const std::wstring& path) {
  if (path.empty()) {
    return CollectResult<KernelDump>::Failure("No file was given");
  }
  for (const wchar_t* variable : kDebuggerVariables) {
    SetEnvironmentVariableW(variable, nullptr);
  }

  const HMODULE library = LoadLibraryExW(L"dbgeng.dll", nullptr,
                                         LOAD_LIBRARY_SEARCH_SYSTEM32);
  if (library == nullptr) {
    return CollectResult<KernelDump>::Failure(
        "Windows has no debugger engine: " +
        wevt::FormatWin32Error(GetLastError()));
  }
  // Never unloaded: the process ends after this one file.
  const auto create = reinterpret_cast<DebugCreateFunction>(
      GetProcAddress(library, "DebugCreate"));
  if (create == nullptr) {
    return CollectResult<KernelDump>::Failure(
        "The debugger engine of Windows cannot be used");
  }

  Engine engine;
  HRESULT result = CreateEngine(create, &engine);
  if (FAILED(result)) {
    return Failure("The debugger engine of Windows did not start", result);
  }
  result = engine.client->OpenDumpFileWide(path.c_str(), 0);
  if (FAILED(result)) {
    return Failure("The file cannot be opened as a dump", result);
  }
  // The engine reads the file only here (IDebugClient::OpenDumpFile, Remarks).
  result = engine.control->WaitForEvent(DEBUG_WAIT_DEFAULT, kOpenTimeoutMs);
  if (result != S_OK) {
    return Failure("The dump cannot be read", result);
  }

  ULONG debuggee_class = 0;
  ULONG qualifier = 0;
  result = engine.control->GetDebuggeeType(&debuggee_class, &qualifier);
  if (FAILED(result) || debuggee_class != DEBUG_CLASS_KERNEL) {
    return CollectResult<KernelDump>::Failure(
        "The file is the dump of an app, not of a blue screen");
  }

  KernelDump dump;
  ULONG code = 0;
  result = engine.control->ReadBugCheckData(
      &code, &dump.parameters[0], &dump.parameters[1], &dump.parameters[2],
      &dump.parameters[3]);
  if (FAILED(result)) {
    return Failure("The dump has no stop code", result);
  }
  dump.stop_code = code;

  // The rest is worth showing when it is there and no reason to fail.
  ULONG seconds = 0;
  if (SUCCEEDED(engine.control->GetCurrentTimeDate(&seconds))) {
    dump.crash_unix_ms = static_cast<std::int64_t>(seconds) * 1000;
  }
  if (SUCCEEDED(engine.control->GetCurrentSystemUpTime(&seconds))) {
    dump.uptime_seconds = seconds;
  }
  ULONG processors = 0;
  if (SUCCEEDED(engine.control->GetNumberProcessors(&processors))) {
    dump.processor_count = processors;
  }
  ULONG platform = 0;
  ULONG major = 0;
  ULONG minor = 0;
  ULONG kernel_major = 0;
  ULONG kernel_minor = 0;
  if (SUCCEEDED(engine.control->GetSystemVersionValues(
          &platform, &major, &minor, &kernel_major, &kernel_minor))) {
    dump.windows_build = kernel_minor;  // the build, such as 26100
  }
  ReadModules(engine.symbols.Get(), &dump);
  ReadStack(engine, &dump);
  ReadHardware(engine.memory.Get(), &dump);
  return CollectResult<KernelDump>::Success(std::move(dump));
}

}  // namespace pulse
