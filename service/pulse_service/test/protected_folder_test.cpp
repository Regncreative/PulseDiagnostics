// The folder of the history is closed to other users, also when it existed
// before with open access or as a link (ADR-018 A5).

#include "windows/protected_folder.hpp"

#include <cstdlib>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <string>

#define WIN32_LEAN_AND_MEAN
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <Windows.h>
#include <AclAPI.h>
#include <sddl.h>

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

std::wstring AccessListOf(const std::filesystem::path& path) {
  PSECURITY_DESCRIPTOR descriptor = nullptr;
  CHECK(GetNamedSecurityInfoW(path.c_str(), SE_FILE_OBJECT,
                              DACL_SECURITY_INFORMATION, nullptr, nullptr,
                              nullptr, nullptr, &descriptor) == ERROR_SUCCESS);
  LPWSTR text = nullptr;
  CHECK(ConvertSecurityDescriptorToStringSecurityDescriptorW(
      descriptor, SDDL_REVISION_1, DACL_SECURITY_INFORMATION, &text, nullptr));
  std::wstring out(text);
  LocalFree(text);
  LocalFree(descriptor);
  return out;
}

void SetAccessList(const std::filesystem::path& path, const wchar_t* sddl) {
  PSECURITY_DESCRIPTOR descriptor = nullptr;
  CHECK(ConvertStringSecurityDescriptorToSecurityDescriptorW(
      sddl, SDDL_REVISION_1, &descriptor, nullptr));
  CHECK(SetFileSecurityW(path.c_str(), DACL_SECURITY_INFORMATION, descriptor));
  LocalFree(descriptor);
}

bool NamesOnlyTrustedAccounts(const std::wstring& access_list) {
  // Users, Everyone and Authenticated Users in their short form.
  return access_list.find(L";;;BU)") == std::wstring::npos &&
         access_list.find(L";;;WD)") == std::wstring::npos &&
         access_list.find(L";;;AU)") == std::wstring::npos;
}

}  // namespace

int main() {
  namespace fs = std::filesystem;
  const fs::path root =
      fs::temp_directory_path() /
      ("pulse_protected_folder_" + std::to_string(GetCurrentProcessId()));
  fs::create_directories(root);
  std::string error;

  // Created closed, and its files inherit that.
  const fs::path created = root / L"created";
  CHECK(pulse::EnsureProtectedFolder(created.wstring(), &error));
  CHECK(NamesOnlyTrustedAccounts(AccessListOf(created)));
  std::ofstream(created / L"file") << "x";
  CHECK(NamesOnlyTrustedAccounts(AccessListOf(created / L"file")));
  // Asking again changes nothing.
  CHECK(pulse::EnsureProtectedFolder(created.wstring(), &error));

  // An own folder with open access is closed, together with its files.
  const fs::path open = root / L"open";
  fs::create_directories(open);
  std::ofstream(open / L"file") << "x";
  SetAccessList(open, L"D:(A;OICI;FA;;;WD)");
  CHECK(!NamesOnlyTrustedAccounts(AccessListOf(open)));
  CHECK(pulse::EnsureProtectedFolder(open.wstring(), &error));
  CHECK(NamesOnlyTrustedAccounts(AccessListOf(open)));
  CHECK(fs::exists(open / L"file"));

  // A file in its place is refused.
  std::ofstream(root / L"taken") << "x";
  CHECK(!pulse::EnsureProtectedFolder((root / L"taken").wstring(), &error));
  CHECK(!error.empty());

  // So is a link: it could lead anywhere. Creating one needs a right that
  // not every account has.
  std::error_code link_error;
  fs::create_directory_symlink(open, root / L"link", link_error);
  if (!link_error) {
    CHECK(!pulse::EnsureProtectedFolder((root / L"link").wstring(), &error));
  }

  std::error_code ignored;
  fs::remove_all(root, ignored);
  std::cout << "protected_folder_tests passed\n";
  return 0;
}
