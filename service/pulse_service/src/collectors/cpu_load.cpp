#include "collectors/cpu_load.hpp"

#include <windows.h>

#include <pdh.h>
#include <pdhmsg.h>

#include <algorithm>
#include <cstdint>
#include <cwchar>
#include <utility>

namespace pulse {
namespace {

constexpr wchar_t kTotalCounter[] =
    L"\\Processor Information(_Total)\\% Processor Utility";
constexpr wchar_t kProcessorsCounter[] =
    L"\\Processor Information(*)\\% Processor Utility";

bool IsValid(DWORD status) {
  return status == PDH_CSTATUS_VALID_DATA || status == PDH_CSTATUS_NEW_DATA;
}

double AsPercent(double value) { return std::clamp(value, 0.0, 100.0); }

/// Group and number of "0,5"; nothing for "0,_Total" and "_Total".
std::optional<std::pair<unsigned long, unsigned long>> GroupAndNumber(
    const std::wstring& instance) {
  constexpr wchar_t kDigits[] = L"0123456789";
  const size_t comma = instance.find(L',');
  if (comma == std::wstring::npos) return std::nullopt;
  const std::wstring group = instance.substr(0, comma);
  const std::wstring number = instance.substr(comma + 1);
  if (group.empty() || number.empty() ||
      group.find_first_not_of(kDigits) != std::wstring::npos ||
      number.find_first_not_of(kDigits) != std::wstring::npos) {
    return std::nullopt;
  }
  return std::make_pair(std::wcstoul(group.c_str(), nullptr, 10),
                        std::wcstoul(number.c_str(), nullptr, 10));
}

}  // namespace

std::vector<double> LogicalProcessorLoad(
    std::vector<ProcessorCounterValue> values) {
  using Position = std::pair<unsigned long, unsigned long>;
  std::vector<std::pair<Position, double>> processors;
  processors.reserve(values.size());
  for (const auto& value : values) {
    if (const auto position = GroupAndNumber(value.instance)) {
      processors.emplace_back(*position, AsPercent(value.value));
    }
  }
  std::sort(processors.begin(), processors.end(),
            [](const auto& a, const auto& b) { return a.first < b.first; });
  std::vector<double> load;
  load.reserve(processors.size());
  for (const auto& processor : processors) load.push_back(processor.second);
  return load;
}

void CpuLoadCounters::AddTo(void* query) {
  Clear();
  PDH_HCOUNTER counter = nullptr;
  if (PdhAddEnglishCounterW(static_cast<PDH_HQUERY>(query), kTotalCounter, 0,
                            &counter) == ERROR_SUCCESS) {
    total_ = counter;
  }
  counter = nullptr;
  if (PdhAddEnglishCounterW(static_cast<PDH_HQUERY>(query), kProcessorsCounter,
                            0, &counter) == ERROR_SUCCESS) {
    processors_ = counter;
  }
}

void CpuLoadCounters::Clear() {
  total_ = nullptr;
  processors_ = nullptr;
}

std::optional<double> CpuLoadCounters::Total() const {
  if (total_ == nullptr) return std::nullopt;
  PDH_FMT_COUNTERVALUE value{};
  if (PdhGetFormattedCounterValue(static_cast<PDH_HCOUNTER>(total_),
                                  PDH_FMT_DOUBLE, nullptr,
                                  &value) != ERROR_SUCCESS ||
      !IsValid(value.CStatus)) {
    return std::nullopt;
  }
  return AsPercent(value.doubleValue);
}

std::vector<double> CpuLoadCounters::LogicalProcessors() const {
  if (processors_ == nullptr) return {};
  const auto counter = static_cast<PDH_HCOUNTER>(processors_);
  DWORD size = 0;
  DWORD count = 0;
  if (PdhGetFormattedCounterArrayW(counter, PDH_FMT_DOUBLE, &size, &count,
                                   nullptr) != static_cast<PDH_STATUS>(PDH_MORE_DATA) ||
      size == 0) {
    return {};
  }
  // The names stand behind the array in the same buffer.
  std::vector<uint64_t> buffer((size + sizeof(uint64_t) - 1) /
                               sizeof(uint64_t));
  auto* items =
      reinterpret_cast<PDH_FMT_COUNTERVALUE_ITEM_W*>(buffer.data());
  if (PdhGetFormattedCounterArrayW(counter, PDH_FMT_DOUBLE, &size, &count,
                                   items) != ERROR_SUCCESS) {
    return {};
  }
  std::vector<ProcessorCounterValue> values;
  values.reserve(count);
  for (DWORD i = 0; i < count; ++i) {
    if (items[i].szName == nullptr || !IsValid(items[i].FmtValue.CStatus)) {
      continue;
    }
    values.push_back({items[i].szName, items[i].FmtValue.doubleValue});
  }
  return LogicalProcessorLoad(std::move(values));
}

}  // namespace pulse
