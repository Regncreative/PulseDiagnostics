#pragma once

#include <map>
#include <string>

namespace pulse {

/// Finds out who made a driver from the file with the same name on this PC:
/// in System32\drivers, System32 or the driver store. A driver in a dump has
/// no such information of its own.
class InstalledDriverFiles {
 public:
  InstalledDriverFiles();

  /// CompanyName of the file, or "" when this PC has no such file or it names
  /// no company. `file_name` must be a plain file name.
  [[nodiscard]] std::string CompanyOf(const std::string& file_name);

 private:
  [[nodiscard]] const std::wstring* FindInDriverStore(std::wstring file_name);

  std::wstring system_folder_;
  bool driver_store_read_ = false;
  /// Lower-case file name → one path.
  std::map<std::wstring, std::wstring> driver_store_;
};

}  // namespace pulse
