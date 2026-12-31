#pragma once

#include <optional>
#include <string>
#include <vector>

namespace pulse {

/// One instance of the PDH object "Processor Information" and its value.
/// "0,5" is logical processor 5 of processor group 0; "0,_Total" and "_Total"
/// are the averages of a group and of the PC.
struct ProcessorCounterValue {
  std::wstring instance;
  double value = 0.0;
};

/// Load of each logical processor in percent, ordered by group and number.
/// Averages and names that are not "group,number" are left out.
[[nodiscard]] std::vector<double> LogicalProcessorLoad(
    std::vector<ProcessorCounterValue> values);

/// Load of the processor: the share of time in which it was not idle.
///
/// Reads "% Processor Time", as Task Manager does on all its pages since the
/// Windows 11 updates of 2025. "% Processor Utility", which Task Manager used
/// before, also grows with the clock speed: a processor that runs a third
/// above its base speed shows 95 % while it is busy for 71 % of the time.
class CpuLoadCounters {
 public:
  /// Adds the counters to an open PDH query (PDH_HQUERY). The values are
  /// those between the last two PdhCollectQueryData calls of that query.
  void AddTo(void* query);

  /// Forgets the counters. Call it when their query is closed.
  void Clear();

  /// Load of the whole PC, 0 to 100, or nothing when Windows has no value.
  [[nodiscard]] std::optional<double> Total() const;

  /// Load of every logical processor, or nothing when Windows has no value.
  [[nodiscard]] std::vector<double> LogicalProcessors() const;

 private:
  void* total_ = nullptr;
  void* processors_ = nullptr;
};

}  // namespace pulse
