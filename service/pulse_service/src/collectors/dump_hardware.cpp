#include "collectors/dump_hardware.hpp"

#include "inventory/smbios_table.hpp"

#include <cstring>
#include <utility>

namespace pulse {
namespace {

// The table of a PC has a few KB, that of a big server some hundred.
constexpr std::size_t kMaxTableBytes = 1024 * 1024;

}  // namespace

bool LooksLikeFirmwareTable(const std::uint8_t* header,
                            std::size_t block_size) {
  if (block_size <= kFirmwareTableHeader || block_size > kMaxTableBytes) {
    return false;
  }
  std::uint32_t length = 0;
  std::memcpy(&length, header + 4, sizeof(length));
  return length == block_size - kFirmwareTableHeader;
}

std::optional<DumpHardware> ReadDumpHardware(const std::uint8_t* block,
                                             std::size_t size) {
  if (!LooksLikeFirmwareTable(block, size)) {
    return std::nullopt;
  }
  inventory::SmbiosTable table = inventory::ParseRawSmbiosData(block, size);
  if (!table.complete || !table.has_bios) {
    return std::nullopt;
  }
  DumpHardware out;
  for (auto& module : table.memory_modules) {
    if (!module.has_configured_speed_mts) {
      continue;
    }
    DumpHardware candidate;
    candidate.memory_type = std::move(module.memory_type);
    candidate.memory_speed_mts = module.configured_speed_mts;
    if (module.has_speed_mts) {
      candidate.memory_rated_speed_mts = module.speed_mts;
    }
    if (out.memory_speed_mts == 0 ||
        candidate.MemoryAboveRatedMts() > out.MemoryAboveRatedMts()) {
      out = std::move(candidate);
    }
  }
  out.bios_version = std::move(table.bios.version);
  out.bios_date = std::move(table.bios.release_date);
  return out;
}

}  // namespace pulse
