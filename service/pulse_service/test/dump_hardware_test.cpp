// Reads made-up SMBIOS tables (DMTF DSP0134) in the form that
// GetSystemFirmwareTable returns and that Windows puts into larger dumps.

#include "collectors/dump_hardware.hpp"

#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <iostream>
#include <string>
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
using Bytes = std::vector<std::uint8_t>;

void Put16(Bytes* bytes, std::size_t at, std::uint16_t value) {
  std::memcpy(bytes->data() + at, &value, sizeof(value));
}

/// A structure with its strings. `length` is the size of its fixed part.
Bytes Structure(std::uint8_t type, std::uint8_t length,
                const std::vector<std::string>& strings = {}) {
  Bytes out(length, 0);
  out[0] = type;
  out[1] = length;
  for (const auto& text : strings) {
    out.insert(out.end(), text.begin(), text.end());
    out.push_back(0);
  }
  out.resize(out.size() + (strings.empty() ? 2 : 1), 0);
  return out;
}

Bytes Bios() {
  Bytes bios = Structure(0, 0x18, {"Sample Vendor", "4.10", "10/17/2024"});
  bios[0x04] = 1;
  bios[0x05] = 2;
  bios[0x08] = 3;
  return bios;
}

Bytes Memory(std::uint16_t rated, std::uint16_t in_use,
             std::uint16_t size_mb = 16384) {
  Bytes memory =
      Structure(17, 0x28, {"DIMM 0", "Sample Memory", "SECRET-SERIAL"});
  Put16(&memory, 0x0C, size_mb);
  memory[0x10] = 1;
  memory[0x12] = 0x22;  // DDR5
  Put16(&memory, 0x15, rated);
  memory[0x17] = 2;
  memory[0x18] = 3;
  Put16(&memory, 0x20, in_use);
  return memory;
}

Bytes Block(const std::vector<Bytes>& structures, bool with_end = true) {
  Bytes out = {0, 3, 4, 0, 0, 0, 0, 0};
  for (const auto& structure : structures) {
    out.insert(out.end(), structure.begin(), structure.end());
  }
  if (with_end) {
    const Bytes end = Structure(127, 4);
    out.insert(out.end(), end.begin(), end.end());
  }
  const auto length = static_cast<std::uint32_t>(out.size() - 8);
  std::memcpy(out.data() + 4, &length, sizeof(length));
  return out;
}

std::optional<DumpHardware> Read(const Bytes& block) {
  return ReadDumpHardware(block.data(), block.size());
}

void ReadsMemoryAndBios() {
  const auto hardware = Read(Block({Bios(), Memory(4800, 6000)}));
  CHECK(hardware.has_value());
  CHECK(hardware->bios_version == "4.10");
  CHECK(hardware->bios_date == "10/17/2024");
  CHECK(hardware->memory_type == "DDR5");
  CHECK(hardware->memory_speed_mts == 6000);
  CHECK(hardware->memory_rated_speed_mts == 4800);
  CHECK(hardware->MemoryAboveRatedMts() == 1200);
}

void TakesTheModuleFurthestAboveItsSpeed() {
  const auto hardware =
      Read(Block({Bios(), Memory(0, 0, 0), Memory(4800, 4800),
                  Memory(4800, 5600), Memory(5600, 5600)}));
  CHECK(hardware->memory_speed_mts == 5600);
  CHECK(hardware->memory_rated_speed_mts == 4800);
}

void SlowerThanRatedIsNotAbove() {
  CHECK(Read(Block({Bios(), Memory(5600, 4800)}))->MemoryAboveRatedMts() == 0);
  // The firmware does not say how fast the memory may run.
  const auto unknown = Read(Block({Bios(), Memory(0, 6000)}));
  CHECK(unknown->memory_speed_mts == 6000);
  CHECK(unknown->MemoryAboveRatedMts() == 0);
}

void WorksWithoutMemoryModules() {
  const auto hardware = Read(Block({Bios()}));
  CHECK(hardware->bios_version == "4.10");
  CHECK(hardware->memory_speed_mts == 0);
}

void RefusesEverythingElse() {
  const Bytes good = Block({Bios(), Memory(4800, 6000)});
  CHECK(!Read({}));
  CHECK(!Read(Bytes(8, 0)));
  CHECK(!Read(Bytes(4096, 0)));
  CHECK(!Read(Bytes(4096, 0xFF)));
  CHECK(!Read(Block({Memory(4800, 6000)})));  // every table has a BIOS entry
  CHECK(!Read(Block({Bios(), Memory(4800, 6000)}, false)));  // no end

  Bytes longer = good;
  longer.push_back(0);
  CHECK(!Read(longer));

  // A structure that claims more bytes than the block has.
  Bytes overlong = Block({Bios()}, false);
  overlong[8 + 1] = 0xFF;
  CHECK(!Read(overlong));

  // Cut anywhere, with a length field that fits: must not read past the end.
  for (std::size_t size = 9; size < good.size(); ++size) {
    Bytes cut(good.begin(), good.begin() + static_cast<std::ptrdiff_t>(size));
    const auto length = static_cast<std::uint32_t>(size - 8);
    std::memcpy(cut.data() + 4, &length, sizeof(length));
    (void)Read(cut);
  }
}

}  // namespace

int main() {
  ReadsMemoryAndBios();
  TakesTheModuleFurthestAboveItsSpeed();
  SlowerThanRatedIsNotAbove();
  WorksWithoutMemoryModules();
  RefusesEverythingElse();
  std::cout << "dump_hardware_tests passed\n";
  return 0;
}
