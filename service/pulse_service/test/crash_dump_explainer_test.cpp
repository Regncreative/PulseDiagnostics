#include "intelligence/crash_dump_explainer.hpp"

#include <cstdlib>
#include <iostream>
#include <string>
#include <variant>
#include <vector>

// CI builds Release, where assert() is compiled out; fail loudly instead.
#define CHECK(condition)                                                  \
  do {                                                                    \
    if (!(condition)) {                                                   \
      std::cerr << __FILE__ << ":" << __LINE__ << " CHECK failed: "       \
                << #condition << "\n";                                    \
      std::exit(1);                                                       \
    }                                                                     \
  } while (false)

namespace {

using namespace pulse;

constexpr std::uint64_t kKernel = 0xFFFFF80000000000;
constexpr std::uint64_t kTcpip = 0xFFFFF80010000000;
constexpr std::uint64_t kNetworkCard = 0xFFFFF80020000000;
constexpr std::uint64_t kGraphics = 0xFFFFF80030000000;
constexpr std::uint32_t kSize = 0x100000;

KernelDump SampleDump(std::vector<std::uint64_t> stack) {
  KernelDump dump;
  dump.stop_code = 0x4E;
  dump.parameters = {0x99, 0x6A3855, 3, 0xFFFFFFFFC0000005};
  dump.crash_unix_ms = 1798437678000;
  dump.uptime_seconds = 114;
  dump.windows_build = 26100;
  dump.processor_count = 12;
  dump.modules = {{"\\SystemRoot\\system32\\ntoskrnl.exe", kKernel, kSize},
                  {"tcpip.sys", kTcpip, kSize},
                  {"samplenet.sys", kNetworkCard, kSize},
                  {"samplegpu.sys", kGraphics, kSize}};
  dump.unloaded_modules = {"dam.sys"};
  dump.stack = std::move(stack);
  return dump;
}

std::string CompanyOf(const std::string& name) {
  return name == "tcpip.sys" || name == "ntoskrnl.exe"
             ? "Microsoft Corporation"
             : "";
}

bool Contains(const std::string& text, const std::string& part) {
  return text.find(part) != std::string::npos;
}

void NamesTheFirstDriverThatIsNotFromMicrosoft() {
  const auto out = ExplainKernelDump(
      SampleDump({kKernel + 5, 0, kTcpip + 9, kNetworkCard + 1, kTcpip + 2,
                  kGraphics + kSize - 1}),
      CompanyOf);
  CHECK(out.stop_code_name == "PFN_LIST_CORRUPT");
  CHECK(out.parameters.size() == 4);
  CHECK(out.parameters[3] == "0xFFFFFFFFC0000005");
  CHECK(out.drivers.size() == 4);
  CHECK(out.drivers[0].name == "ntoskrnl.exe");
  CHECK(out.drivers[0].stack_position == 0);  // on every crash stack
  CHECK(out.drivers[1].stack_position == 1);
  CHECK(out.drivers[1].company == "Microsoft Corporation");
  CHECK(out.drivers[2].stack_position == 2);
  CHECK(out.drivers[3].stack_position == 3);
  CHECK(out.unloaded_drivers == std::vector<std::string>{"dam.sys"});
  CHECK(out.suspect_driver == "samplenet.sys");
  CHECK(out.has_stack);
  CHECK(Contains(out.summary, "PFN_LIST_CORRUPT"));
  CHECK(!out.recommendation.empty());
}

void SaysWhenThereIsNoSuspect() {
  // One byte past the end of a driver is not inside it.
  const auto out = ExplainKernelDump(
      SampleDump({kKernel + 5, kTcpip + 9, kGraphics + kSize}), CompanyOf);
  CHECK(out.drivers[3].stack_position == 0);
  CHECK(out.suspect_driver.empty());
  CHECK(out.has_stack);
}

void DoesNotSuspectTheDriversThatWriteTheDump() {
  KernelDump dump = SampleDump({kGraphics + 1, kNetworkCard + 1});
  dump.modules[3].image_name = "dump_storahci.sys";
  const auto out = ExplainKernelDump(dump, CompanyOf);
  CHECK(out.drivers[3].stack_position == 0);
  CHECK(out.suspect_driver == "samplenet.sys");
}

void SaysWhenTheFileHasNoStack() {
  const auto out = ExplainKernelDump(SampleDump({}), CompanyOf);
  CHECK(!out.has_stack);
  CHECK(out.suspect_driver.empty());
}

void KeepsAnUnknownStopCode() {
  KernelDump dump = SampleDump({});
  dump.stop_code = 0xDEAD;
  const auto out = ExplainKernelDump(dump, CompanyOf);
  CHECK(out.stop_code == 0xDEAD);
  CHECK(out.stop_code_name.empty());
  CHECK(Contains(out.summary, "0x0000DEAD"));
}

void TrustsNoNameFromTheFile() {
  CHECK(DumpModuleFileName("\\SystemRoot\\system32\\ntoskrnl.exe") ==
        "ntoskrnl.exe");
  CHECK(DumpModuleFileName("samplegpu.sys") == "samplegpu.sys");
  CHECK(DumpModuleFileName("a.sys:stream").empty());
  CHECK(DumpModuleFileName("C:\\x\\..").empty());
  CHECK(DumpModuleFileName("a\n.sys").empty());
  CHECK(DumpModuleFileName("folder\\").empty());
}

void SurvivesTheWire() {
  KernelDump dump = SampleDump({kKernel + 5, kNetworkCard + 1});
  dump.hardware = {"4.10", "10/17/2024", "DDR5", 6000, 4800};
  ipc::Envelope envelope;
  envelope.body = ExplainKernelDump(dump, CompanyOf);
  std::vector<std::uint8_t> bytes;
  ipc::Envelope decoded;
  CHECK(ipc::EncodeEnvelope(envelope, &bytes));
  CHECK(ipc::DecodeEnvelope(bytes.data(), bytes.size(), &decoded));
  CHECK(std::holds_alternative<ipc::CrashDump>(decoded.body));
  const auto& in = std::get<ipc::CrashDump>(envelope.body);
  const auto& out = std::get<ipc::CrashDump>(decoded.body);
  CHECK(out.stop_code == in.stop_code);
  CHECK(out.stop_code_name == in.stop_code_name);
  CHECK(out.parameters == in.parameters);
  CHECK(out.crash_unix_ms == in.crash_unix_ms);
  CHECK(out.uptime_seconds == 114);
  CHECK(out.windows_build == 26100);
  CHECK(out.processor_count == 12);
  CHECK(out.drivers.size() == 4);
  CHECK(out.drivers[1].company == "Microsoft Corporation");
  CHECK(out.drivers[2].stack_position == 1);
  CHECK(out.unloaded_drivers == in.unloaded_drivers);
  CHECK(out.title == in.title && out.summary == in.summary);
  CHECK(out.recommendation == in.recommendation);
  CHECK(out.summary_texts.size() == in.summary_texts.size());
  CHECK(out.suspect_driver == "samplenet.sys");
  CHECK(out.memory_type == "DDR5");
  CHECK(out.memory_speed_mts == 6000);
  CHECK(out.memory_rated_speed_mts == 4800);
  CHECK(out.bios_version == "4.10");
  CHECK(out.bios_date == "10/17/2024");
  CHECK(out.has_stack);
}

}  // namespace

int main() {
  NamesTheFirstDriverThatIsNotFromMicrosoft();
  SaysWhenThereIsNoSuspect();
  DoesNotSuspectTheDriversThatWriteTheDump();
  SaysWhenTheFileHasNoStack();
  KeepsAnUnknownStopCode();
  TrustsNoNameFromTheFile();
  SurvivesTheWire();
  std::cout << "crash_dump_explainer_tests passed\n";
  return 0;
}
