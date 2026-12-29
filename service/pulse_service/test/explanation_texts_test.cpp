// Checks what the translations of the app rely on (ADR-017):
//  - each title, summary and recommendation can be put together again from its
//    text IDs and values;
//  - shared/explanation_texts/en.json lists the texts of the service.
//
// Usage: explanation_texts_tests <en.json> [--write]

#include "intelligence/app_crash_explainer.hpp"
#include "intelligence/crash_dump_explainer.hpp"
#include "intelligence/event_intelligence.hpp"
#include "intelligence/explanation_texts.hpp"
#include "ipc/event_mapper.hpp"

#include <algorithm>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <iostream>
#include <iterator>
#include <map>
#include <optional>
#include <set>
#include <string>
#include <string_view>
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

const std::map<std::string, std::string>& Catalog() {
  static const std::map<std::string, std::string> kTexts =
      AllExplanationTexts();
  return kTexts;
}

/// IDs seen in explanations so far.
std::set<std::string>& SeenIds() {
  static std::set<std::string> ids;
  return ids;
}

/// Names in braces, in the order the text first uses them.
std::vector<std::string> ValueNames(const std::string& text) {
  std::vector<std::string> names;
  for (std::size_t open = text.find('{'); open != std::string::npos;
       open = text.find('{', open + 1)) {
    const std::size_t close = text.find('}', open);
    CHECK(close != std::string::npos);
    std::string name = text.substr(open + 1, close - open - 1);
    if (std::find(names.begin(), names.end(), name) == names.end()) {
      names.push_back(std::move(name));
    }
  }
  return names;
}

/// What the app does with a translation: look up the ID, put the values in.
std::string PutTogether(const std::vector<ipc::ExplanationText>& texts) {
  std::string out;
  for (const auto& text : texts) {
    SeenIds().insert(text.id);
    const auto entry = Catalog().find(text.id);
    if (entry == Catalog().end()) {
      std::cerr << "Not in the catalog: " << text.id << "\n";
      std::exit(1);
    }
    std::string sentence = entry->second;
    // The service sends exactly the values the text names.
    CHECK(ValueNames(sentence).size() == text.values.size());
    for (const auto& value : text.values) {
      const std::string placeholder = "{" + value.name + "}";
      const std::size_t at = sentence.find(placeholder);
      CHECK(at != std::string::npos);
      sentence.replace(at, placeholder.size(), value.value);
    }
    if (!out.empty()) {
      out += ' ';
    }
    out += sentence;
  }
  return out;
}

void CheckField(const std::string& english,
                const std::vector<ipc::ExplanationText>& texts) {
  const std::string from_ids = PutTogether(texts);
  if (from_ids != english) {
    std::cerr << "English text: " << english << "\nFrom its IDs: " << from_ids
              << "\n";
    std::exit(1);
  }
}

void CheckInsight(const EventInsight& insight) {
  CHECK(!insight.title.empty());
  CheckField(insight.title, insight.title_texts);
  CheckField(insight.summary, insight.summary_texts);
  CheckField(insight.recommendation, insight.recommendation_texts);
}

ipc::TimelineEvent Event(const std::string& provider, std::uint32_t id,
                         const std::string& xml = "",
                         ipc::Severity severity = ipc::Severity::Error) {
  ipc::TimelineEvent event;
  event.provider_name = provider;
  event.win_event_id = id;
  event.severity = severity;
  event.raw_xml = xml;
  return event;
}

EventInsight Explain(const ipc::TimelineEvent& event) {
  EventInsight insight = EventIntelligence().Analyze(event);
  CheckInsight(insight);
  return insight;
}

std::string Data(const std::string& name, const std::string& value) {
  return "<Data Name='" + name + "'>" + value + "</Data>";
}

/// The rules are found by trying every event ID with every provider;
/// TestEveryTextIsUsed fails when a provider is missing here.
void TestRules() {
  constexpr const char* kProviders[] = {
      "DistributedCOM", "Service Control Manager", "Tcpip", "HttpService",
      "Kernel-General", "EventLog", "User32", "Kernel-Power",
      "Power-Troubleshooter", "Time-Service", "WER-SystemErrorReporting",
      "BugCheck", "Application Error", "Application Hang",
      "Windows Error Reporting", "WindowsUpdateClient", "Kernel-PnP",
      "DiskDiagnostic", "disk", "Security-Auditing", "Display", "Ntfs",
      "DNS-Client", "Dhcp-Client",
      "WLAN-AutoConfig", "Schannel", "Resource-Exhaustion-Detector",
      "Diagnostics-Performance", "GroupPolicy", "Windows Defender", "TPM-WMI"};
  constexpr std::uint32_t kLastEventId = 40000;
  for (const char* provider : kProviders) {
    ipc::TimelineEvent event = Event(provider, 0);
    for (std::uint32_t id = 1; id <= kLastEventId; ++id) {
      event.win_event_id = id;
      const EventInsight insight = EventIntelligence().Analyze(event);
      if (insight.title_texts.at(0).id != "unknown_event.title") {
        CheckInsight(insight);
      }
    }
  }
}

void TestAppCrashes() {
  const std::string app = "C:\\Program Files\\Game\\game.exe";
  struct Module {
    std::string path;
    std::string company;
  };
  const Module kModules[] = {
      {app, ""},
      {"C:\\Program Files\\Game\\engine.dll", ""},
      {"C:\\Windows\\System32\\ntdll.dll", "Microsoft Corporation"},
      {"C:\\Windows\\System32\\DriverStore\\FileRepository\\x\\gpu.dll", ""},
      {"C:\\Windows\\System32\\DriverStore\\FileRepository\\x\\gpu.dll",
       "Contoso Ltd."},
      {"C:\\Program Files\\Overlay\\hook.dll", ""},
      {"C:\\Program Files\\Overlay\\hook.dll", "Contoso Ltd."},
      {"", ""},
      {"unknown", ""}};
  std::vector<std::optional<std::uint32_t>> codes = {
      std::nullopt, 0x12345678, 0x40000015, 0x80000003, 0xC0000005, 0xC0000006,
      0xC0000008,   0xC0000017, 0xC000001D, 0xC0000025, 0xC000008E, 0xC0000094,
      0xC0000096,   0xC00000FD, 0xC0000135, 0xC0000139, 0xC0000142, 0xC0000374,
      0xC0000409,   0xC0000417, 0xC000041D, 0xC0000420, 0xC0000428, 0xC0000602,
      0xC06D007E,   0xC06D007F, 0xE0434352, 0xE0434F4D, 0xE06D7363};
  for (const auto& code : codes) {
    for (const auto& module : kModules) {
      ApplicationFault fault;
      fault.app_name = "game.exe";
      fault.app_path = app;
      fault.module_path = module.path;
      fault.module_name = module.path.empty()
                              ? "engine.dll"
                              : module.path.substr(module.path.rfind('\\') + 1);
      fault.exception_code = code;
      CheckInsight(ExplainApplicationFault(fault, module.company));
    }
  }

  // A name with braces is a value, not a text with values of its own.
  ApplicationFault odd;
  odd.app_name = "{file}.exe";
  odd.module_name = "{app}.dll";
  const EventInsight insight = ExplainApplicationFault(odd, "");
  CheckInsight(insight);
  CHECK(insight.title == "{file} Crashed");
  CHECK(insight.summary.find("happened in {app}.dll.") != std::string::npos);

  Explain(Event("Application Hang", 1002, Data("AppName", "game.exe")));
}

void TestServices() {
  for (const std::uint32_t id : {7031u, 7034u}) {
    for (const char* name : {"Windows Update", "Print Spooler Service"}) {
      const EventInsight insight =
          Explain(Event("Service Control Manager", id, Data("param1", name)));
      CHECK(insight.summary_texts.at(0).values.at(0).name == "service");
      CHECK(insight.summary_texts.at(0).values.at(0).value == name);
      CHECK(insight.summary_texts.size() == (id == 7031 ? 2u : 1u));
    }
  }
}

void TestBlueScreensAndRestarts() {
  // One stop code per cause, and one Pulse does not know.
  const std::uint32_t kStopCodes[] = {0x0A,  0x116, 0x1A, 0x124, 0x7A,
                                      0x133, 0xEF,  0xE2, 0x7FFF};
  for (const std::uint32_t code : kStopCodes) {
    for (const char* sleeping : {"false", "true"}) {
      Explain(Event("Microsoft-Windows-Kernel-Power", 41,
                    Data("BugcheckCode", std::to_string(code)) +
                        Data("SleepInProgress", sleeping)));
    }
    char hex[16];
    std::snprintf(hex, sizeof(hex), "0x%08x", code);
    for (const char* dump : {"", "C:\\Windows\\MEMORY.DMP"}) {
      Explain(Event("Microsoft-Windows-WER-SystemErrorReporting", 1001,
                    Data("param1", std::string(hex) + " (0x0, 0x0)") +
                        Data("param2", dump)));
    }
  }
  for (const char* button : {"0", "133000000000000000"}) {
    Explain(Event("Microsoft-Windows-Kernel-Power", 41,
                  Data("BugcheckCode", "0") +
                      Data("PowerButtonTimestamp", button)));
  }
  Explain(Event("Microsoft-Windows-WHEA-Logger", 18));
  Explain(Event("Microsoft-Windows-WHEA-Logger", 19, "",
                ipc::Severity::Warning));
}

/// The file of a blue screen (ADR-019), with and without a driver to suspect.
void TestCrashDumps() {
  constexpr std::uint64_t kDriver = 0x1000;
  for (const std::uint64_t on_stack : {kDriver, std::uint64_t{0}}) {
    KernelDump dump;
    dump.stop_code = 0x4E;
    dump.modules = {{"driver.sys", kDriver, 0x1000}};
    dump.stack = {on_stack};
    const ipc::CrashDump out =
        ExplainKernelDump(dump, [](const std::string&) { return ""; });
    CheckField(out.title, out.title_texts);
    CheckField(out.summary, out.summary_texts);
    CheckField(out.recommendation, out.recommendation_texts);
    for (const auto& text : out.summary_texts) {
      SeenIds().insert(text.id);
    }
  }
}

void TestWakeSources() {
  const std::string kProvider = "Microsoft-Windows-Power-Troubleshooter";
  for (const char* context : {"", "Windows will run a task.", "A task"}) {
    for (const char* owner : {"", "svchost.exe"}) {
      Explain(Event(kProvider, 1,
                    Data("WakeSourceText", "Timer") +
                        Data("WakeTimerContext", context) +
                        Data("WakeTimerOwner", owner)));
    }
  }
  // Shortened in the title, complete in the summary.
  const std::string source(60, 'x');
  const EventInsight insight =
      Explain(Event(kProvider, 1, Data("WakeSourceText", source)));
  CHECK(insight.title_texts.at(0).values.at(0).value.size() < source.size());
  CHECK(insight.summary_texts.at(0).values.at(0).value == source);
}

void TestUnknownEvents() {
  const EventInsight unknown = Explain(Event("Contoso-App", 7));
  CHECK(unknown.title == "Contoso-App \xC2\xB7 Event 7");
  Explain(Event("Contoso-App", 0));

  // The summary is the message Windows wrote: nothing to translate.
  ipc::TimelineEvent with_message = Event("Contoso-App", 7);
  with_message.message = "The backup finished.";
  const EventInsight insight = EventIntelligence().Analyze(with_message);
  CHECK(insight.summary == "The backup finished.");
  CHECK(insight.summary_texts.empty());
  CheckField(insight.title, insight.title_texts);
}

/// The IDs reach the message the app gets.
void TestMapper() {
  EventRecord record;
  record.provider_name = "Microsoft-Windows-Kernel-Power";
  record.event_id = 41;
  record.raw_xml = Data("BugcheckCode", "159");
  const ipc::TimelineEvent event = ToTimelineEvent(record);
  CheckField(event.title, event.title_texts);
  CheckField(event.summary, event.summary_texts);
  CheckField(event.recommendation, event.recommendation_texts);
  CHECK(event.title_texts.at(0).id == "blue_screen.title_restarted");
}

/// Texts no explanation uses would be translated for nothing.
void TestEveryTextIsUsed() {
  for (const auto& [id, text] : Catalog()) {
    // The test event of the Diagnostics page is made by the pipe server.
    if (!SeenIds().contains(id) && !id.starts_with("test_event.")) {
      std::cerr << "No explanation in this test uses " << id << "\n";
      std::exit(1);
    }
  }
}

std::string JsonString(const std::string& text) {
  std::string out = "\"";
  for (const char c : text) {
    CHECK(static_cast<unsigned char>(c) >= 0x20);
    if (c == '"' || c == '\\') {
      out += '\\';
    }
    out += c;
  }
  return out + "\"";
}

/// en.json: one line per text, ordered by ID.
std::string CatalogAsJson() {
  std::string out = "{\n";
  std::size_t left = Catalog().size();
  for (const auto& [id, text] : Catalog()) {
    std::string values;
    for (const auto& name : ValueNames(text)) {
      values += (values.empty() ? "" : ", ") + JsonString(name);
    }
    out += "  " + JsonString(id) + ": {\"text\": " + JsonString(text) +
           ", \"values\": [" + values + "]}" + (--left > 0 ? "," : "") + "\n";
  }
  return out + "}\n";
}

void WriteFile(const char* path) {
  std::ofstream out(path, std::ios::binary | std::ios::trunc);
  out << CatalogAsJson();
  out.close();
  CHECK(static_cast<bool>(out));
  std::cout << "Wrote " << Catalog().size() << " texts to " << path << "\n";
}

void TestFileIsUpToDate(const char* path) {
  std::ifstream in(path, std::ios::binary);
  std::string content((std::istreambuf_iterator<char>(in)),
                      std::istreambuf_iterator<char>());
  std::erase(content, '\r');  // Git may check it out with CRLF.
  if (content != CatalogAsJson()) {
    std::cerr << path
              << " does not match the texts of the service. If a text now says "
                 "something else, give it a new ID. Then run "
                 "explanation_texts_tests <en.json> --write and commit the "
                 "file.\n";
    std::exit(1);
  }
}

}  // namespace

int main(int argc, char** argv) {
  CHECK(argc >= 2);
  if (argc == 3 && std::string_view(argv[2]) == "--write") {
    WriteFile(argv[1]);
    return 0;
  }
  TestRules();
  TestAppCrashes();
  TestServices();
  TestBlueScreensAndRestarts();
  TestCrashDumps();
  TestWakeSources();
  TestUnknownEvents();
  TestMapper();
  TestEveryTextIsUsed();
  TestFileIsUpToDate(argv[1]);
  std::cout << "explanation_texts_tests: all passed\n";
  return 0;
}
