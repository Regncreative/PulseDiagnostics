#include "intelligence/dotnet_error.hpp"

#include "intelligence/crash_explainer.hpp"
#include "util/text_match.hpp"

namespace pulse {
namespace {

// The event has one text. Its first line names the app, a later one the
// exception, each after a label and a colon:
//
//   Application: Tool.exe
//   CoreCLR Version: 10.0.1126.37416
//   .NET Version: 10.0.11
//   Description: The process was terminated due to an unhandled exception.
//   Exception Info: System.InvalidOperationException: Sequence has no elements
//      at Tool.Program.Main()
//
// Source: eventreporter.cpp in github.com/dotnet/runtime. .NET Framework
// writes the labels in the language of Windows, so they are not compared.

constexpr std::size_t kLongestTypeName = 200;

bool IsNameStart(char c) {
  return (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || c == '_';
}

bool IsNamePart(char c) {
  // '+' joins a type to the one it is declared in, '`' counts type parameters.
  return IsNameStart(c) || (c >= '0' && c <= '9') || c == '+' || c == '`';
}

/// "Tool.exe" for "Application: Tool.exe"; empty without a colon.
std::string_view AfterLabel(std::string_view line) {
  const std::size_t colon = line.find(':');
  if (colon == std::string_view::npos) {
    return {};
  }
  line.remove_prefix(colon + 1);
  while (!line.empty() && (line.front() == ' ' || line.front() == '\t')) {
    line.remove_prefix(1);
  }
  while (!line.empty() && (line.back() == ' ' || line.back() == '\r')) {
    line.remove_suffix(1);
  }
  return line;
}

/// The type name `text` starts with, such as "System.IO.IOException". It needs
/// a namespace, which tells it from a word, and no part may start with a digit,
/// which tells it from a version. Empty when there is none.
std::string_view LeadingTypeName(std::string_view text) {
  std::size_t end = 0;
  bool part_starts = true;
  bool has_namespace = false;
  while (end < text.size()) {
    const char c = text[end];
    if (c == '.' && !part_starts) {
      part_starts = true;
      has_namespace = true;
    } else if (part_starts ? IsNameStart(c) : IsNamePart(c)) {
      part_starts = false;
    } else {
      break;
    }
    ++end;
  }
  const bool ends_here = end == text.size() || text[end] == ':' ||
                         text[end] == ' ' || text[end] == '[';
  if (!has_namespace || part_starts || !ends_here || end > kLongestTypeName) {
    return {};
  }
  return text.substr(0, end);
}

bool SameName(std::string_view a, std::string_view b) {
  return a.size() == b.size() && ContainsIgnoreCase(a, b);
}

}  // namespace

std::optional<DotNetError> ParseDotNetError(
    std::string_view event_xml, std::optional<std::uint32_t> process_id,
    std::int64_t timestamp_unix_ms) {
  const auto data = ReadEventData(event_xml);
  if (data.empty()) {
    return std::nullopt;
  }
  DotNetError error;
  // Older Windows builds write 0 for events of classic providers.
  if (process_id && *process_id != 0) {
    error.process_id = process_id;
  }
  error.timestamp_unix_ms = timestamp_unix_ms;

  std::string_view rest = data.front().value;
  while (!rest.empty()) {
    const std::size_t end = rest.find('\n');
    const std::string_view line = rest.substr(0, end);
    rest = end == std::string_view::npos ? std::string_view()
                                         : rest.substr(end + 1);
    if (error.app_name.empty()) {
      error.app_name = std::string(AfterLabel(line));
      if (error.app_name.empty()) {
        return std::nullopt;
      }
      continue;
    }
    // Indented lines are the calls that led to the error.
    if (!line.empty() && (line.front() == ' ' || line.front() == '\t')) {
      break;
    }
    const std::string_view type = LeadingTypeName(AfterLabel(line));
    if (!type.empty()) {
      error.exception_type = std::string(type);
      return error;
    }
  }
  return std::nullopt;
}

const DotNetError* FindDotNetError(const std::vector<DotNetError>& errors,
                                   std::string_view app_name,
                                   std::optional<std::uint32_t> process_id,
                                   std::int64_t crash_unix_ms) {
  const DotNetError* found = nullptr;
  for (const DotNetError& error : errors) {
    const std::int64_t before = crash_unix_ms - error.timestamp_unix_ms;
    if (before < 0 || before > kDotNetErrorWindowMs ||
        !SameName(error.app_name, app_name)) {
      continue;
    }
    if (error.process_id && process_id && *error.process_id != *process_id) {
      continue;
    }
    if (found == nullptr ||
        error.timestamp_unix_ms > found->timestamp_unix_ms) {
      found = &error;
    }
  }
  return found;
}

}  // namespace pulse
