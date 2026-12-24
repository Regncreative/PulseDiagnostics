#pragma once

#include <string>

namespace pulse {

/// Makes sure `path` is a folder that only this process's account, SYSTEM and
/// Administrators can open, and creates it if needed (ADR-018 A5).
///
/// %ProgramData%\Pulse lets every user create folders, so an existing one is
/// not trusted: a link, or a folder that belongs to somebody else and is not
/// empty, is refused. A wrong access list on an own folder is corrected.
/// Returns false with the reason in `error`.
[[nodiscard]] bool EnsureProtectedFolder(const std::wstring& path,
                                         std::string* error);

}  // namespace pulse
