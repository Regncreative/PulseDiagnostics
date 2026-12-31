#include "windows/installed_driver_files.hpp"

#include "windows/file_version_info.hpp"
#include "windows/wevt_helpers.hpp"

#include <algorithm>
#include <cwctype>
#include <filesystem>
#include <system_error>
#include <utility>

#define WIN32_LEAN_AND_MEAN
#include <Windows.h>

namespace pulse {
namespace {

constexpr wchar_t kCompanyName[] = L"CompanyName";

std::wstring ToLower(std::wstring text) {
  std::ranges::transform(text, text.begin(), [](wchar_t c) {
    return static_cast<wchar_t>(std::towlower(c));
  });
  return text;
}

}  // namespace

InstalledDriverFiles::InstalledDriverFiles() {
  wchar_t folder[MAX_PATH] = L"";
  const UINT length = GetSystemDirectoryW(folder, MAX_PATH);
  if (length != 0 && length < MAX_PATH) {
    system_folder_.assign(folder, length);
  }
}

const std::wstring* InstalledDriverFiles::FindInDriverStore(
    std::wstring file_name) {
  if (!driver_store_read_) {
    driver_store_read_ = true;
    std::error_code error;
    const std::filesystem::path store =
        std::filesystem::path(system_folder_) / L"DriverStore" /
        L"FileRepository";
    for (const auto& package :
         std::filesystem::directory_iterator(store, error)) {
      std::error_code package_error;
      for (const auto& file : std::filesystem::directory_iterator(
               package.path(), package_error)) {
        std::wstring name = ToLower(file.path().filename().wstring());
        if (name.ends_with(L".sys")) {
          driver_store_.emplace(std::move(name), file.path().wstring());
        }
      }
    }
  }
  const auto found = driver_store_.find(ToLower(std::move(file_name)));
  return found == driver_store_.end() ? nullptr : &found->second;
}

std::string InstalledDriverFiles::CompanyOf(const std::string& file_name) {
  if (system_folder_.empty() || file_name.empty()) {
    return {};
  }
  const std::wstring name = wevt::Utf8ToWide(file_name);
  for (const wchar_t* folder : {L"\\drivers\\", L"\\"}) {
    std::string company =
        QueryFileVersionString(system_folder_ + folder + name, kCompanyName);
    if (!company.empty()) {
      return company;
    }
  }
  const std::wstring* path = FindInDriverStore(name);
  return path == nullptr ? std::string()
                         : QueryFileVersionString(*path, kCompanyName);
}

}  // namespace pulse
