#include "collectors/event_log_channel_catalog.hpp"

#include "logging/logger.hpp"
#include "windows/wevt_helpers.hpp"

#include <sddl.h>

#include <algorithm>
#include <memory>

namespace pulse {
namespace {

constexpr DWORD kChannelPathInitialChars = 256;

/// Groups every signed-in user's token carries.
bool IsOrdinaryUserSid(PSID sid) {
  static constexpr WELL_KNOWN_SID_TYPE kOrdinaryUserGroups[] = {
      WinWorldSid, WinAuthenticatedUserSid, WinBuiltinUsersSid,
      WinInteractiveSid};
  for (const WELL_KNOWN_SID_TYPE group : kOrdinaryUserGroups) {
    BYTE buffer[SECURITY_MAX_SID_SIZE];
    DWORD size = sizeof(buffer);
    if (CreateWellKnownSid(group, nullptr, buffer, &size) &&
        EqualSid(sid, buffer)) {
      return true;
    }
  }
  return false;
}

/// Reads the channel's access descriptor (EvtChannelConfigAccess, a string).
bool GetChannelAccessDescriptor(EVT_HANDLE config, std::wstring* out,
                                DWORD* out_error) {
  DWORD used = 0;
  if (EvtGetChannelConfigProperty(config, EvtChannelConfigAccess, 0, 0, nullptr,
                                  &used)) {
    *out_error = ERROR_INVALID_DATA;  // a string never fits in zero bytes
    return false;
  }
  if (GetLastError() != ERROR_INSUFFICIENT_BUFFER) {
    *out_error = GetLastError();
    return false;
  }
  std::vector<EVT_VARIANT> buffer((used + sizeof(EVT_VARIANT) - 1) /
                                  sizeof(EVT_VARIANT));
  if (!EvtGetChannelConfigProperty(
          config, EvtChannelConfigAccess, 0,
          static_cast<DWORD>(buffer.size() * sizeof(EVT_VARIANT)),
          buffer.data(), &used)) {
    *out_error = GetLastError();
    return false;
  }
  if (buffer[0].Type != EvtVarTypeString || buffer[0].StringVal == nullptr) {
    *out_error = ERROR_INVALID_DATA;
    return false;
  }
  *out = buffer[0].StringVal;
  return true;
}

/// Reads one fixed-size channel config property; false when unavailable.
bool GetChannelConfigVariant(EVT_HANDLE config,
                             EVT_CHANNEL_CONFIG_PROPERTY_ID property,
                             EVT_VARIANT* out) {
  DWORD used = 0;
  return EvtGetChannelConfigProperty(config, property, 0, sizeof(EVT_VARIANT),
                                     out, &used) != FALSE;
}

/// Lower-cases ASCII only: channel names are ASCII in practice, and this keeps
/// the comparison locale-independent.
char AsciiLower(char c) {
  return (c >= 'A' && c <= 'Z') ? static_cast<char>(c - 'A' + 'a') : c;
}

bool ContainsPath(const std::vector<std::string>& paths, const std::string& path) {
  return std::any_of(paths.begin(), paths.end(), [&](const std::string& p) {
    return ChannelPathEquals(p, path);
  });
}

}  // namespace

ipc::EventLogChannelType ChannelTypeFromEvt(std::uint32_t evt_type) {
  switch (evt_type) {
    case EvtChannelTypeAdmin:
      return ipc::EventLogChannelType::Admin;
    case EvtChannelTypeOperational:
      return ipc::EventLogChannelType::Operational;
    case EvtChannelTypeAnalytic:
      return ipc::EventLogChannelType::Analytic;
    case EvtChannelTypeDebug:
      return ipc::EventLogChannelType::Debug;
    default:
      return ipc::EventLogChannelType::Unknown;
  }
}

ipc::EventLogChannelAccess ChannelAccessFromError(unsigned long win32_error) {
  switch (win32_error) {
    case ERROR_SUCCESS:
      return ipc::EventLogChannelAccess::Readable;
    case ERROR_ACCESS_DENIED:
      return ipc::EventLogChannelAccess::Denied;
    case ERROR_EVT_CHANNEL_NOT_FOUND:
      return ipc::EventLogChannelAccess::NotFound;
    default:
      return ipc::EventLogChannelAccess::Error;
  }
}

bool IsTrackableChannelType(ipc::EventLogChannelType type) {
  return type == ipc::EventLogChannelType::Admin ||
         type == ipc::EventLogChannelType::Operational;
}

bool ChannelPathEquals(const std::string& a, const std::string& b) {
  if (a.size() != b.size()) {
    return false;
  }
  for (std::size_t i = 0; i < a.size(); ++i) {
    if (AsciiLower(a[i]) != AsciiLower(b[i])) {
      return false;
    }
  }
  return true;
}

void SortChannelsByPath(std::vector<ipc::EventLogChannelInfo>* channels) {
  std::sort(channels->begin(), channels->end(),
            [](const ipc::EventLogChannelInfo& a,
               const ipc::EventLogChannelInfo& b) {
              return std::lexicographical_compare(
                  a.path.begin(), a.path.end(), b.path.begin(), b.path.end(),
                  [](char x, char y) { return AsciiLower(x) < AsciiLower(y); });
            });
}

bool EnumerateChannelPaths(std::vector<std::wstring>* out_paths,
                           unsigned long* out_error) {
  out_paths->clear();
  wevt::EvtHandle channel_enum(EvtOpenChannelEnum(nullptr, 0));
  if (!channel_enum) {
    if (out_error != nullptr) {
      *out_error = GetLastError();
    }
    return false;
  }

  std::wstring buffer(kChannelPathInitialChars, L'\0');
  for (;;) {
    DWORD used = 0;
    if (EvtNextChannelPath(channel_enum.get(), static_cast<DWORD>(buffer.size()),
                           buffer.data(), &used)) {
      // `used` counts the terminating null.
      out_paths->emplace_back(buffer.data(), used > 0 ? used - 1 : 0);
      continue;
    }
    const DWORD error = GetLastError();
    if (error == ERROR_NO_MORE_ITEMS) {
      break;
    }
    if (error == ERROR_INSUFFICIENT_BUFFER) {
      buffer.assign(used, L'\0');
      continue;
    }
    if (out_error != nullptr) {
      *out_error = error;
    }
    return false;
  }

  if (out_error != nullptr) {
    *out_error = ERROR_SUCCESS;
  }
  return true;
}

ipc::EventLogChannelInfo ProbeChannel(const std::wstring& path) {
  ipc::EventLogChannelInfo info;
  info.path = wevt::WideToUtf8(path);

  wevt::EvtHandle config(EvtOpenChannelConfig(nullptr, path.c_str(), 0));
  if (!config) {
    const DWORD error = GetLastError();
    info.access = ChannelAccessFromError(error);
    info.detail = wevt::FormatWin32Error(error);
    return info;
  }

  EVT_VARIANT value{};
  if (GetChannelConfigVariant(config.get(), EvtChannelConfigType, &value) &&
      value.Type == EvtVarTypeUInt32) {
    info.type = ChannelTypeFromEvt(value.UInt32Val);
  }
  value = EVT_VARIANT{};
  if (GetChannelConfigVariant(config.get(), EvtChannelConfigEnabled, &value) &&
      value.Type == EvtVarTypeBoolean) {
    info.enabled = value.BooleanVal != FALSE;
  }

  // Analytic / Debug are never tracked: skip the log probe for them.
  if (!IsTrackableChannelType(info.type)) {
    return info;
  }

  // EvtOpenLog checks the channel's read access for the calling account, so
  // under LocalService it reports the same denial EvtSubscribe would.
  wevt::EvtHandle log(EvtOpenLog(nullptr, path.c_str(), EvtOpenChannelPath));
  if (!log) {
    const DWORD error = GetLastError();
    info.access = ChannelAccessFromError(error);
    info.detail = wevt::FormatWin32Error(error);
    return info;
  }

  // LocalService can read it; every signed-in user must be able to as well.
  std::wstring access_descriptor;
  DWORD access_error = ERROR_SUCCESS;
  if (!GetChannelAccessDescriptor(config.get(), &access_descriptor,
                                  &access_error)) {
    info.access = ipc::EventLogChannelAccess::Error;
    info.detail = "Could not read the log's access rules: " +
                  wevt::FormatWin32Error(access_error);
    return info;
  }
  if (!OrdinaryUsersCanReadChannel(access_descriptor)) {
    info.access = ipc::EventLogChannelAccess::Denied;
    info.detail =
        "Windows lets only administrators or certain groups read this log.";
    return info;
  }
  info.access = ipc::EventLogChannelAccess::Readable;

  value = EVT_VARIANT{};
  DWORD used = 0;
  if (EvtGetLogInfo(log.get(), EvtLogNumberOfLogRecords, sizeof(EVT_VARIANT),
                    &value, &used) &&
      value.Type == EvtVarTypeUInt64) {
    info.record_count = value.UInt64Val;
    info.has_record_count = true;
  }
  return info;
}

bool OrdinaryUsersCanReadChannel(const std::wstring& sddl) {
  PSECURITY_DESCRIPTOR descriptor = nullptr;
  if (!ConvertStringSecurityDescriptorToSecurityDescriptorW(
          sddl.c_str(), SDDL_REVISION_1, &descriptor, nullptr)) {
    return false;
  }
  const std::unique_ptr<void, decltype(&LocalFree)> owned(descriptor,
                                                          &LocalFree);

  BOOL present = FALSE;
  BOOL defaulted = FALSE;
  PACL dacl = nullptr;
  if (!GetSecurityDescriptorDacl(descriptor, &present, &dacl, &defaulted)) {
    return false;
  }
  // No DACL, or a NULL one, grants every access.
  if (!present || dacl == nullptr) {
    return true;
  }

  // Windows stops at the first entry that denies or grants the right.
  for (DWORD i = 0; i < dacl->AceCount; ++i) {
    void* ace = nullptr;
    if (!GetAce(dacl, i, &ace)) {
      return false;
    }
    const auto* header = static_cast<const ACE_HEADER*>(ace);
    if ((header->AceFlags & INHERIT_ONLY_ACE) != 0) {
      continue;  // applies to child objects only
    }
    switch (header->AceType) {
      case ACCESS_ALLOWED_ACE_TYPE: {
        auto* allowed = static_cast<ACCESS_ALLOWED_ACE*>(ace);
        if ((allowed->Mask & kChannelReadAccess) != 0 &&
            IsOrdinaryUserSid(&allowed->SidStart)) {
          return true;
        }
        break;
      }
      case ACCESS_DENIED_ACE_TYPE:
      case ACCESS_DENIED_CALLBACK_ACE_TYPE: {
        // Same layout up to the SID; a conditional deny counts as a deny.
        auto* denied = static_cast<ACCESS_DENIED_ACE*>(ace);
        if ((denied->Mask & (kChannelReadAccess | GENERIC_READ | GENERIC_ALL)) !=
                0 &&
            IsOrdinaryUserSid(&denied->SidStart)) {
          return false;
        }
        break;
      }
      case ACCESS_DENIED_OBJECT_ACE_TYPE:
      case ACCESS_DENIED_CALLBACK_OBJECT_ACE_TYPE:
        return false;  // not parsed: assume it denies
      default:
        break;  // other grants are not counted
    }
  }
  return false;  // never granted: denied
}

bool ListTrackableChannels(const std::vector<std::string>& built_in,
                           const std::vector<std::string>& tracked,
                           ChannelEnumeration* out, std::string* out_error) {
  out->channels.clear();
  out->skipped_channels = 0;

  std::vector<std::wstring> paths;
  unsigned long error = ERROR_SUCCESS;
  if (!EnumerateChannelPaths(&paths, &error)) {
    if (out_error != nullptr) {
      *out_error = "EvtOpenChannelEnum failed: " +
                   wevt::FormatWin32Error(static_cast<DWORD>(error));
    }
    Logger::Instance().Error("EventLogChannelCatalog",
                             "Channel enumeration failed: " +
                                 wevt::FormatWin32Error(static_cast<DWORD>(error)));
    return false;
  }

  out->channels.reserve(paths.size());
  std::uint32_t unreadable_config = 0;
  for (const std::wstring& path : paths) {
    ipc::EventLogChannelInfo info = ProbeChannel(path);
    if (!IsTrackableChannelType(info.type)) {
      // Unknown type means the configuration itself could not be read.
      if (info.type == ipc::EventLogChannelType::Unknown) {
        ++unreadable_config;
      }
      ++out->skipped_channels;
      continue;
    }
    info.built_in = ContainsPath(built_in, info.path);
    info.tracked = !info.built_in && ContainsPath(tracked, info.path);
    out->channels.push_back(std::move(info));
  }
  SortChannelsByPath(&out->channels);

  Logger::Instance().Info(
      "EventLogChannelCatalog",
      "Listed channels=" + std::to_string(out->channels.size()) +
          " skipped=" + std::to_string(out->skipped_channels) +
          " unreadable_config=" + std::to_string(unreadable_config));
  return true;
}

}  // namespace pulse
