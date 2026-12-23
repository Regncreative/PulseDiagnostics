#include "windows/account_sid.hpp"

#include "logging/logger.hpp"
#include "windows/wevt_helpers.hpp"

#define WIN32_LEAN_AND_MEAN
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <Windows.h>
#include <sddl.h>
#include <wtsapi32.h>

#include <cstdlib>
#include <vector>

namespace pulse {
namespace {

std::wstring TokenUserSid(HANDLE token) {
  DWORD needed = 0;
  GetTokenInformation(token, TokenUser, nullptr, 0, &needed);
  if (needed == 0) return {};
  std::vector<std::uint8_t> buffer(needed);
  if (!GetTokenInformation(token, TokenUser, buffer.data(), needed, &needed)) {
    return {};
  }
  return SidToWideString(
      reinterpret_cast<TOKEN_USER*>(buffer.data())->User.Sid);
}

std::wstring SessionString(std::uint32_t session_id, WTS_INFO_CLASS what) {
  LPWSTR value = nullptr;
  DWORD bytes = 0;
  if (!WTSQuerySessionInformationW(WTS_CURRENT_SERVER_HANDLE, session_id, what,
                                   &value, &bytes) ||
      value == nullptr) {
    return {};
  }
  std::wstring out(value);
  WTSFreeMemory(value);
  return out;
}

}  // namespace

std::wstring SidToWideString(void* sid) {
  if (sid == nullptr || !IsValidSid(sid)) return {};
  LPWSTR value = nullptr;
  if (!ConvertSidToStringSidW(sid, &value)) return {};
  std::wstring out(value);
  LocalFree(value);
  return out;
}

std::wstring CurrentAccountSid() {
  HANDLE token = nullptr;
  if (!OpenProcessToken(GetCurrentProcess(), TOKEN_QUERY, &token)) return {};
  const std::wstring sid = TokenUserSid(token);
  CloseHandle(token);
  return sid;
}

std::string SessionUserSid(std::uint32_t session_id) {
  const std::wstring user = SessionString(session_id, WTSUserName);
  if (user.empty()) return {};  // nobody has signed in yet
  const std::wstring domain = SessionString(session_id, WTSDomainName);
  const std::wstring account = domain.empty() ? user : domain + L"\\" + user;

  std::vector<std::uint8_t> sid(SECURITY_MAX_SID_SIZE);
  DWORD sid_bytes = static_cast<DWORD>(sid.size());
  std::wstring found_domain(256, L'\0');
  DWORD domain_length = static_cast<DWORD>(found_domain.size());
  SID_NAME_USE use = SidTypeUnknown;
  if (!LookupAccountNameW(nullptr, account.c_str(), sid.data(), &sid_bytes,
                          found_domain.data(), &domain_length, &use) ||
      use != SidTypeUser) {
    return {};
  }
  return wevt::WideToUtf8(SidToWideString(sid.data()));
}

PipeClientIdentity IdentifyPipeClient(void* pipe_handle) {
  PipeClientIdentity identity;
  if (!ImpersonateNamedPipeClient(static_cast<HANDLE>(pipe_handle))) {
    return identity;
  }
  HANDLE token = nullptr;
  // Open the token as the service: the client may lack the right to.
  const BOOL opened =
      OpenThreadToken(GetCurrentThread(), TOKEN_QUERY, TRUE, &token);
  if (!RevertToSelf()) {
    // The thread would go on with the rights of the client. Microsoft's
    // guidance for this case is to end the process.
    Logger::Instance().Error("AccountSid", "RevertToSelf failed; stopping");
    std::abort();
  }
  if (opened) {
    identity.user_sid = wevt::WideToUtf8(TokenUserSid(token));
    CloseHandle(token);
  }
  return identity;
}

}  // namespace pulse
