#pragma once

#include "models/kernel_dump.hpp"

#include <cstddef>
#include <cstdint>
#include <optional>

namespace pulse {

/// Bytes at the start of a block that LooksLikeFirmwareTable needs.
constexpr std::size_t kFirmwareTableHeader = 8;

/// Whether a data block of a dump with these first 8 bytes and this size can
/// be the SMBIOS table, in the form GetSystemFirmwareTable returns it
/// (RawSMBIOSData): its length field covers exactly the rest of the block.
/// The IDs of the blocks are not documented, so the content decides.
[[nodiscard]] bool LooksLikeFirmwareTable(const std::uint8_t* header,
                                          std::size_t block_size);

/// Nothing when the block is not a complete SMBIOS table.
[[nodiscard]] std::optional<DumpHardware> ReadDumpHardware(
    const std::uint8_t* block, std::size_t size);

}  // namespace pulse
