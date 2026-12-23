#pragma once

#include <cstdint>
#include <string>

namespace pulse {

/// "S-1-5-…", or empty when `sid` is not valid.
[[nodiscard]] std::wstring SidToWideString(void* sid);

/// SID of the account this process runs under; empty when it cannot be read.
[[nodiscard]] std::wstring CurrentAccountSid();

/// SID of the user signed in to a Windows session, or empty when nobody is or
/// Windows does not tell. May ask a domain controller, so do not call it on a
/// thread that serves clients.
[[nodiscard]] std::string SessionUserSid(std::uint32_t session_id);

/// Who is at the other end of a pipe.
struct PipeClientIdentity {
  std::string user_sid;  // empty when it could not be read
};

/// Reads the user of a connected pipe client. Windows requires that a message
/// was read from the pipe before (ImpersonateNamedPipeClient).
[[nodiscard]] PipeClientIdentity IdentifyPipeClient(void* pipe_handle);

}  // namespace pulse
