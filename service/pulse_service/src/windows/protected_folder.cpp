#include "windows/protected_folder.hpp"

#include "windows/account_sid.hpp"
#include "windows/wevt_helpers.hpp"

#define WIN32_LEAN_AND_MEAN
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <Windows.h>
#include <AclAPI.h>
#include <sddl.h>

#include <memory>

namespace pulse {
namespace {

struct LocalFreeDeleter {
  void operator()(void* memory) const { LocalFree(memory); }
};
using SecurityDescriptor = std::unique_ptr<void, LocalFreeDeleter>;

constexpr wchar_t kSystemSid[] = L"S-1-5-18";
constexpr wchar_t kAdministratorsSid[] = L"S-1-5-32-544";

bool IsTrusted(PSID sid, const std::wstring& own_sid) {
  const std::wstring value = SidToWideString(sid);
  return !value.empty() && (value == own_sid || value == kSystemSid ||
                            value == kAdministratorsSid);
}

/// Full access for the three trusted accounts, inherited by everything
/// inside; P keeps out what the parent folder grants.
std::wstring AccessList(const std::wstring& own_sid) {
  return L"D:P(A;OICI;FA;;;SY)(A;OICI;FA;;;BA)(A;OICI;FA;;;" + own_sid + L")";
}

SecurityDescriptor ParseAccessList(const std::wstring& own_sid) {
  PSECURITY_DESCRIPTOR descriptor = nullptr;
  if (!ConvertStringSecurityDescriptorToSecurityDescriptorW(
          AccessList(own_sid).c_str(), SDDL_REVISION_1, &descriptor, nullptr)) {
    return nullptr;
  }
  return SecurityDescriptor(descriptor);
}

struct FolderSecurity {
  SecurityDescriptor descriptor;
  PSID owner = nullptr;
  PACL access_list = nullptr;
};

bool ReadSecurity(const std::wstring& path, FolderSecurity* out) {
  PSECURITY_DESCRIPTOR descriptor = nullptr;
  if (GetNamedSecurityInfoW(
          path.c_str(), SE_FILE_OBJECT,
          OWNER_SECURITY_INFORMATION | DACL_SECURITY_INFORMATION, &out->owner,
          nullptr, &out->access_list, nullptr, &descriptor) != ERROR_SUCCESS) {
    return false;
  }
  out->descriptor.reset(descriptor);
  return true;
}

/// Nothing is inherited from the parent and only trusted accounts are named.
bool IsClosed(const FolderSecurity& security, const std::wstring& own_sid) {
  SECURITY_DESCRIPTOR_CONTROL control = 0;
  DWORD revision = 0;
  if (!GetSecurityDescriptorControl(security.descriptor.get(), &control,
                                    &revision) ||
      (control & SE_DACL_PROTECTED) == 0 || security.access_list == nullptr) {
    return false;  // no access list at all means access for everyone
  }
  for (DWORD i = 0; i < security.access_list->AceCount; ++i) {
    void* entry = nullptr;
    if (!GetAce(security.access_list, i, &entry)) return false;
    const auto* header = static_cast<const ACE_HEADER*>(entry);
    if (header->AceType != ACCESS_ALLOWED_ACE_TYPE) return false;
    auto* allowed = static_cast<ACCESS_ALLOWED_ACE*>(entry);
    if (!IsTrusted(&allowed->SidStart, own_sid)) return false;
  }
  return true;
}

bool Create(const std::wstring& path, const std::wstring& own_sid) {
  const SecurityDescriptor descriptor = ParseAccessList(own_sid);
  if (!descriptor) return false;
  SECURITY_ATTRIBUTES attributes{};
  attributes.nLength = sizeof(attributes);
  attributes.lpSecurityDescriptor = descriptor.get();
  return CreateDirectoryW(path.c_str(), &attributes) != FALSE;
}

bool Close(const std::wstring& path, const std::wstring& own_sid) {
  const SecurityDescriptor descriptor = ParseAccessList(own_sid);
  BOOL present = FALSE;
  BOOL defaulted = FALSE;
  PACL access_list = nullptr;
  if (!descriptor || !GetSecurityDescriptorDacl(descriptor.get(), &present,
                                                &access_list, &defaulted) ||
      !present) {
    return false;
  }
  std::wstring target = path;  // the call takes a non-const string
  return SetNamedSecurityInfoW(
             target.data(), SE_FILE_OBJECT,
             DACL_SECURITY_INFORMATION | PROTECTED_DACL_SECURITY_INFORMATION,
             nullptr, nullptr, access_list, nullptr) == ERROR_SUCCESS;
}

}  // namespace

bool EnsureProtectedFolder(const std::wstring& path, std::string* error) {
  const std::wstring own_sid = CurrentAccountSid();
  if (own_sid.empty()) {
    *error = "The account of this process could not be read";
    return false;
  }

  DWORD attributes = GetFileAttributesW(path.c_str());
  if (attributes != INVALID_FILE_ATTRIBUTES &&
      (attributes & FILE_ATTRIBUTE_REPARSE_POINT) == 0 &&
      (attributes & FILE_ATTRIBUTE_DIRECTORY) != 0) {
    FolderSecurity security;
    if (!ReadSecurity(path, &security) ||
        !IsTrusted(security.owner, own_sid)) {
      // Somebody else made it. Empty, it can be replaced; what it contains
      // is not Pulse's to delete.
      if (!RemoveDirectoryW(path.c_str())) {
        *error = "The folder belongs to another account";
        return false;
      }
      attributes = INVALID_FILE_ATTRIBUTES;
    }
  }

  if (attributes == INVALID_FILE_ATTRIBUTES) {
    if (!Create(path, own_sid)) {
      *error = "The folder could not be created: " +
               wevt::FormatWin32Error(GetLastError());
      return false;
    }
  } else if ((attributes & FILE_ATTRIBUTE_REPARSE_POINT) != 0 ||
             (attributes & FILE_ATTRIBUTE_DIRECTORY) == 0) {
    *error = "The path is a link or a file, not a folder";
    return false;
  }

  FolderSecurity security;
  if (!ReadSecurity(path, &security)) {
    *error = "The access list of the folder could not be read";
    return false;
  }
  if (IsClosed(security, own_sid)) return true;
  if (!Close(path, own_sid) || !ReadSecurity(path, &security) ||
      !IsClosed(security, own_sid)) {
    *error = "The access list of the folder could not be corrected";
    return false;
  }
  return true;
}

}  // namespace pulse
