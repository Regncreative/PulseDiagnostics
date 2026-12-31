#include "intelligence/crash_dump_explainer.hpp"

#include "intelligence/bugcheck_catalog.hpp"
#include "intelligence/crash_explainer.hpp"
#include "util/text_match.hpp"

#include <algorithm>
#include <cinttypes>
#include <cstdio>
#include <utility>
#include <vector>

namespace pulse {
namespace {

constexpr std::string_view kMicrosoft = "Microsoft Corporation";

// The core of Windows is on every crash stack: it writes the dump.
constexpr std::string_view kWindowsCore[] = {"ntoskrnl.exe", "hal.dll"};

// Windows loads the drivers that write the dump a second time under this name.
// They run after the crash, not before it.
constexpr std::string_view kDumpWriterPrefix = "dump_";

bool IsDumpWriter(std::string_view name) {
  return name.size() > kDumpWriterPrefix.size() &&
         ContainsIgnoreCase(name.substr(0, kDumpWriterPrefix.size()),
                            kDumpWriterPrefix);
}

bool IsWindowsCore(std::string_view name) {
  return std::ranges::any_of(kWindowsCore, [&](std::string_view core) {
    return name.size() == core.size() && ContainsIgnoreCase(name, core);
  });
}

std::string FormatParameter(std::uint64_t value) {
  char text[24];
  std::snprintf(text, sizeof(text), "0x%016" PRIX64, value);
  return text;
}

const DumpModule* FindModule(const KernelDump& dump, std::uint64_t address) {
  const auto found = std::ranges::find_if(
      dump.modules, [&](const DumpModule& module) {
        return address >= module.base && address - module.base < module.size;
      });
  return found == dump.modules.end() ? nullptr : &*found;
}

}  // namespace

std::string DumpModuleFileName(std::string_view image_name) {
  if (const auto slash = image_name.find_last_of("\\/");
      slash != std::string_view::npos) {
    image_name.remove_prefix(slash + 1);
  }
  const bool is_name = std::ranges::none_of(image_name, [](char c) {
    return static_cast<unsigned char>(c) < 0x20 || c == ':';
  });
  return is_name && image_name != ".." && image_name != "."
             ? std::string(image_name)
             : std::string();
}

ipc::CrashDump ExplainKernelDump(const KernelDump& dump,
                                 const DriverCompanyLookup& company_of) {
  EventInsight insight =
      ExplainStopCode(ExplanationById("blue_screen.title_crashed"),
                      dump.stop_code);

  ipc::CrashDump out;
  out.stop_code = dump.stop_code;
  if (const BugcheckInfo* info = FindBugcheck(dump.stop_code)) {
    out.stop_code_name = info->name;
  }
  for (const std::uint64_t parameter : dump.parameters) {
    out.parameters.push_back(FormatParameter(parameter));
  }
  out.crash_unix_ms = dump.crash_unix_ms;
  out.uptime_seconds = dump.uptime_seconds;
  out.windows_build = dump.windows_build;
  out.processor_count = dump.processor_count;

  std::vector<const DumpModule*> on_stack;
  for (const std::uint64_t address : dump.stack) {
    const DumpModule* module = FindModule(dump, address);
    if (module == nullptr ||
        std::ranges::find(on_stack, module) != on_stack.end()) {
      continue;
    }
    const std::string name = DumpModuleFileName(module->image_name);
    if (!IsWindowsCore(name) && !IsDumpWriter(name)) {
      on_stack.push_back(module);
    }
  }

  const ipc::CrashDumpDriver* suspect = nullptr;
  out.drivers.reserve(dump.modules.size());
  for (const DumpModule& module : dump.modules) {
    ipc::CrashDumpDriver driver;
    driver.name = DumpModuleFileName(module.image_name);
    if (driver.name.empty()) {
      continue;
    }
    driver.company = company_of(driver.name);
    const auto position = std::ranges::find(on_stack, &module);
    if (position != on_stack.end()) {
      driver.stack_position =
          static_cast<std::uint32_t>(position - on_stack.begin()) + 1;
    }
    out.drivers.push_back(std::move(driver));
    const ipc::CrashDumpDriver& added = out.drivers.back();
    if (added.stack_position != 0 && added.company != kMicrosoft &&
        (suspect == nullptr ||
         added.stack_position < suspect->stack_position)) {
      suspect = &added;
    }
  }
  for (const std::string& image_name : dump.unloaded_modules) {
    if (std::string name = DumpModuleFileName(image_name); !name.empty()) {
      out.unloaded_drivers.push_back(std::move(name));
    }
  }

  const DumpHardware& hardware = dump.hardware;
  out.bios_version = hardware.bios_version;
  out.bios_date = hardware.bios_date;
  out.memory_type = hardware.memory_type;
  out.memory_speed_mts = hardware.memory_speed_mts;
  out.memory_rated_speed_mts = hardware.memory_rated_speed_mts;

  if (suspect != nullptr) {
    out.suspect_driver = suspect->name;
  }
  out.has_stack = !dump.stack.empty();

  out.title = std::move(insight.title);
  out.summary = std::move(insight.summary);
  out.recommendation = std::move(insight.recommendation);
  out.title_texts = std::move(insight.title_texts);
  out.summary_texts = std::move(insight.summary_texts);
  out.recommendation_texts = std::move(insight.recommendation_texts);
  return out;
}

}  // namespace pulse
