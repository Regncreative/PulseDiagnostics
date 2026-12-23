#pragma once

#include <array>
#include <cstddef>
#include <cstdint>
#include <optional>
#include <string>
#include <vector>

namespace pulse {

/// The five resources Pulse charts, in the order used everywhere (ADR-018).
enum class Resource : std::size_t { Cpu, Memory, Disk, Network, Gpu };
inline constexpr std::size_t kResourceCount = 5;

/// CPU and GPU in % of the whole PC, memory in bytes, disk and network in
/// bytes per second. A value Windows did not report is missing, never zero.
using ResourceValues = std::array<std::optional<double>, kResourceCount>;

/// What one process used since the sample before.
struct ProcessUsage {
  std::string name;  // "blender.exe"
  std::uint32_t session_id = 0;
  ResourceValues values;
};

/// One reading of the whole PC and its processes.
struct MetricSample {
  std::int64_t unix_ms = 0;
  ResourceValues totals;
  std::vector<ProcessUsage> processes;
};

}  // namespace pulse
