#include "intelligence/app_crash_explainer.hpp"

#include "intelligence/crash_explainer.hpp"
#include "intelligence/exception_catalog.hpp"
#include "util/text_match.hpp"

#include <cctype>
#include <limits>

namespace pulse {
namespace {

// Application Error 1000 fields: Windows 11 names them; older builds list the
// same values without names, in this order (the event's message template).
constexpr std::size_t kFaultAppName = 0;
constexpr std::size_t kFaultAppVersion = 1;
constexpr std::size_t kFaultModuleName = 3;
constexpr std::size_t kFaultModuleVersion = 4;
constexpr std::size_t kFaultExceptionCode = 6;
constexpr std::size_t kFaultProcessId = 8;
constexpr std::size_t kFaultAppPath = 10;
constexpr std::size_t kFaultModulePath = 11;

// Application Hang 1002 fields, same rule.
constexpr std::size_t kHangAppName = 0;
constexpr std::size_t kHangAppVersion = 1;
constexpr std::size_t kHangAppPath = 5;

constexpr std::string_view kExecutableExtension = ".exe";
constexpr std::string_view kWindowsFolder = ":\\Windows\\";
constexpr std::string_view kDriverStoreFolder = ":\\Windows\\System32\\DriverStore\\";
constexpr std::string_view kMicrosoft = "Microsoft";

std::string Field(const std::vector<EventDataItem>& data,
                  std::string_view name, std::size_t position) {
  return FindEventDataField(data, name, position).value_or("");
}

bool EqualsIgnoreCase(std::string_view a, std::string_view b) {
  return a.size() == b.size() && ContainsIgnoreCase(a, b);
}

bool StartsWithIgnoreCase(std::string_view text, std::string_view prefix) {
  return text.size() >= prefix.size() &&
         EqualsIgnoreCase(text.substr(0, prefix.size()), prefix);
}

/// "C:\Windows\..." with any drive letter.
bool IsUnderDriveFolder(std::string_view path, std::string_view folder) {
  return path.size() > folder.size() &&
         std::isalpha(static_cast<unsigned char>(path[0])) &&
         StartsWithIgnoreCase(path.substr(1), folder);
}

/// "C:\Program Files\App\" for "C:\Program Files\App\app.exe"; empty without
/// a folder.
std::string_view FolderOf(std::string_view path) {
  const std::size_t slash = path.find_last_of('\\');
  return slash == std::string_view::npos ? std::string_view()
                                         : path.substr(0, slash + 1);
}

/// A .NET exception that says more than "an error in its own code". Meanings
/// from the .NET API reference (learn.microsoft.com/dotnet/api).
struct DotNetExceptionInfo {
  std::string_view type;
  ExplanationTemplate crash_summary;
  ExceptionCause cause = ExceptionCause::ProgramError;
};

constexpr DotNetExceptionInfo kDotNetExceptions[] = {
    {"System.IO.FileNotFoundException",
     ExplanationById("app_crash.after.dotnet_file_not_found"),
     ExceptionCause::MissingFile},
    {"System.UnauthorizedAccessException",
     ExplanationById("app_crash.after.dotnet_access_denied"),
     ExceptionCause::ProgramError},
    {"System.OutOfMemoryException",
     ExplanationById("app_crash.after.dotnet_out_of_memory"),
     ExceptionCause::Resources},
};

constexpr DotNetExceptionInfo kOtherDotNetException = {
    "", ExplanationById("app_crash.after.dotnet_exception_type"),
    ExceptionCause::ProgramError};

const DotNetExceptionInfo& FindDotNetException(std::string_view type) {
  for (const auto& info : kDotNetExceptions) {
    if (info.type == type) {
      return info;
    }
  }
  return kOtherDotNetException;
}

/// First sentence: what made the app close.
void AddCrashSentence(const std::string& app, const ApplicationFault& fault,
                      EventInsight* out) {
  const std::optional<std::uint32_t>& code = fault.exception_code;
  if (!fault.dotnet_exception.empty()) {
    out->AddSummary(FindDotNetException(fault.dotnet_exception).crash_summary,
                    {{"app", app}, {"exception", fault.dotnet_exception}});
  } else if (!code) {
    out->AddSummary(ExplanationById("app_crash.after.unspecified_error"),
                    {{"app", app}});
  } else if (const ExceptionInfo* info = FindException(*code)) {
    out->AddSummary(info->crash_summary, {{"app", app}});
  } else {
    out->AddSummary(ExplanationById("app_crash.after.unknown_code"),
                    {{"app", app}, {"code", FormatExceptionCode(*code)}});
  }
}

/// Second sentence: which file the error happened in and whose it is.
void AddModuleSentence(const ApplicationFault& fault,
                       FaultingModuleOrigin origin, std::string_view company,
                       EventInsight* out) {
  // .NET hands its errors to Windows through a Windows file, which then counts
  // as the file the error happened in. Naming it would only mislead.
  if (!fault.dotnet_exception.empty() &&
      origin == FaultingModuleOrigin::Windows) {
    return;
  }
  if (IsUnknownModule(fault.module_name)) {
    out->AddSummary(ExplanationById("app_crash.file.unknown"));
    return;
  }
  const ipc::ExplanationValue file{"file", fault.module_name};
  const ipc::ExplanationValue from{"company", std::string(company)};
  switch (origin) {
    case FaultingModuleOrigin::App:
      if (EqualsIgnoreCase(fault.module_name, fault.app_name)) {
        out->AddSummary(ExplanationById("app_crash.file.own_program"));
      } else {
        out->AddSummary(ExplanationById("app_crash.file.own_file"), {file});
      }
      return;
    case FaultingModuleOrigin::Windows:
      out->AddSummary(ExplanationById("app_crash.file.windows"), {file});
      return;
    case FaultingModuleOrigin::Driver:
      if (company.empty()) {
        out->AddSummary(ExplanationById("app_crash.file.driver"), {file});
      } else {
        out->AddSummary(ExplanationById("app_crash.file.driver_of_company"),
                        {file, from});
      }
      return;
    case FaultingModuleOrigin::Other:
      if (company.empty()) {
        out->AddSummary(ExplanationById("app_crash.file.other_program"),
                        {file});
      } else {
        out->AddSummary(ExplanationById("app_crash.file.other_company"),
                        {file, from});
      }
      return;
    case FaultingModuleOrigin::Unknown:
      break;
  }
  out->AddSummary(ExplanationById("app_crash.file.origin_unknown"), {file});
}

void AddCrashRecommendation(const ApplicationFault& fault,
                            FaultingModuleOrigin origin, EventInsight* out) {
  if (origin == FaultingModuleOrigin::Driver) {
    out->AddRecommendation(ExplanationById("app_crash.recommendation.driver"));
    return;
  }
  if (origin == FaultingModuleOrigin::Other) {
    out->AddRecommendation(
        ExplanationById("app_crash.recommendation.other_program"),
        {{"file", fault.module_name}});
    return;
  }
  ExceptionCause cause = ExceptionCause::ProgramError;
  if (!fault.dotnet_exception.empty()) {
    cause = FindDotNetException(fault.dotnet_exception).cause;
  } else if (fault.exception_code) {
    if (const ExceptionInfo* info = FindException(*fault.exception_code)) {
      cause = info->cause;
    }
  }
  out->AddRecommendation(ExceptionCauseRecommendation(cause));
}

}  // namespace

std::optional<ApplicationFault> ParseApplicationFault(
    std::string_view event_xml) {
  const auto data = ReadEventData(event_xml);
  ApplicationFault fault;
  fault.app_name = Field(data, "AppName", kFaultAppName);
  if (fault.app_name.empty()) {
    return std::nullopt;
  }
  fault.app_version = Field(data, "AppVersion", kFaultAppVersion);
  fault.app_path = Field(data, "AppPath", kFaultAppPath);
  fault.module_name = Field(data, "ModuleName", kFaultModuleName);
  fault.module_version = Field(data, "ModuleVersion", kFaultModuleVersion);
  fault.module_path = Field(data, "ModulePath", kFaultModulePath);
  // Written as hex without "0x", e.g. "c0000005".
  const auto code = ParseEventDataNumber(
      Field(data, "ExceptionCode", kFaultExceptionCode), 16);
  if (code && *code <= std::numeric_limits<std::uint32_t>::max()) {
    fault.exception_code = static_cast<std::uint32_t>(*code);
  }
  // Hex as well, with or without "0x".
  const auto process_id =
      ParseEventDataNumber(Field(data, "ProcessId", kFaultProcessId), 16);
  if (process_id && *process_id != 0 &&
      *process_id <= std::numeric_limits<std::uint32_t>::max()) {
    fault.process_id = static_cast<std::uint32_t>(*process_id);
  }
  return fault;
}

std::optional<ApplicationHang> ParseApplicationHang(
    std::string_view event_xml) {
  const auto data = ReadEventData(event_xml);
  ApplicationHang hang;
  hang.app_name = Field(data, "AppName", kHangAppName);
  if (hang.app_name.empty()) {
    return std::nullopt;
  }
  hang.app_version = Field(data, "AppVersion", kHangAppVersion);
  hang.app_path = Field(data, "ExeFileName", kHangAppPath);
  return hang;
}

FaultingModuleOrigin ClassifyFaultingModule(const ApplicationFault& fault,
                                            std::string_view module_company) {
  if (IsUnknownModule(fault.module_name) || fault.module_path.empty()) {
    if (!fault.module_name.empty() &&
        EqualsIgnoreCase(fault.module_name, fault.app_name)) {
      return FaultingModuleOrigin::App;
    }
    return FaultingModuleOrigin::Unknown;
  }
  const std::string_view module_path = fault.module_path;
  if (EqualsIgnoreCase(module_path, fault.app_path)) {
    return FaultingModuleOrigin::App;
  }
  // Checked before the app folder: for Windows' own apps (explorer.exe in
  // C:\Windows) every Windows file is also "in the app's folder".
  if (IsUnderDriveFolder(module_path, kDriverStoreFolder)) {
    return FaultingModuleOrigin::Driver;
  }
  if (IsUnderDriveFolder(module_path, kWindowsFolder)) {
    return module_company.empty() ||
                   ContainsIgnoreCase(module_company, kMicrosoft)
               ? FaultingModuleOrigin::Windows
               : FaultingModuleOrigin::Other;
  }
  const std::string_view app_folder = FolderOf(fault.app_path);
  if (app_folder.empty()) {
    return FaultingModuleOrigin::Unknown;
  }
  return StartsWithIgnoreCase(module_path, app_folder)
             ? FaultingModuleOrigin::App
             : FaultingModuleOrigin::Other;
}

EventInsight ExplainApplicationFault(const ApplicationFault& fault,
                                     std::string_view module_company) {
  const FaultingModuleOrigin origin =
      ClassifyFaultingModule(fault, module_company);
  const std::string app = AppDisplayName(fault.app_name);
  EventInsight out;
  out.AddTitle(ExplanationById("app_crash.title"), {{"app", app}});
  AddCrashSentence(app, fault, &out);
  AddModuleSentence(fault, origin, module_company, &out);
  AddCrashRecommendation(fault, origin, &out);
  out.action_required = true;
  out.importance = Importance::High;
  out.category = InsightCategory::Crash;
  return out;
}

EventInsight ExplainApplicationHang(const ApplicationHang& hang) {
  const std::string app = AppDisplayName(hang.app_name);
  EventInsight out;
  out.AddTitle(ExplanationById("app_hang.title"), {{"app", app}});
  out.AddSummary(ExplanationById("app_hang.summary"), {{"app", app}});
  out.AddRecommendation(ExplanationById("app_hang.recommendation"));
  out.action_required = false;
  out.importance = Importance::Medium;
  out.category = InsightCategory::Crash;
  return out;
}

std::string AppDisplayName(std::string_view image_name) {
  if (image_name.size() > kExecutableExtension.size() &&
      EqualsIgnoreCase(
          image_name.substr(image_name.size() - kExecutableExtension.size()),
          kExecutableExtension)) {
    image_name.remove_suffix(kExecutableExtension.size());
  }
  return image_name.empty() ? std::string("An app") : std::string(image_name);
}

bool IsUnknownModule(std::string_view module_name) {
  return module_name.empty() || EqualsIgnoreCase(module_name, "unknown");
}

}  // namespace pulse
