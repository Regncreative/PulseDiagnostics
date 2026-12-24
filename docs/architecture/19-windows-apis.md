# 19 — Windows APIs

## Purpose

Verified Windows APIs for **Pulse v1** (Event Log collector). Future milestone APIs are listed as deferred.

Pulse never invents undocumented APIs.

---

## v1 — Required

### Event Log (Wevtapi)

| Function | Purpose | Reference |
|----------|---------|-----------|
| `EvtSubscribe` | Pull subscription (signal event) | [EvtSubscribe](https://learn.microsoft.com/en-us/windows/win32/api/winevt/nf-winevt-evtsubscribe) |
| `EvtNext` | Batch retrieve | [EvtNext](https://learn.microsoft.com/en-us/windows/win32/api/winevt/nf-winevt-evtnext) |
| `EvtQuery` | Historical / gap fill | [EvtQuery](https://learn.microsoft.com/en-us/windows/win32/api/winevt/nf-winevt-evtquery) |
| `EvtRender` | Values (hot); XML (lazy) | [EvtRender](https://learn.microsoft.com/en-us/windows/win32/api/winevt/nf-winevt-evtrender) |
| `EvtCreateBookmark` / `EvtUpdateBookmark` | Resume | [Bookmarking](https://learn.microsoft.com/en-us/windows/win32/wes/bookmarking-events) |
| `EvtClose` | Release handles | [EvtClose](https://learn.microsoft.com/en-us/windows/win32/api/winevt/nf-winevt-evtclose) |
| `EvtOpenChannelEnum` / `EvtNextChannelPath` | Optional channel list | Channel enum APIs |

Library: `Wevtapi.lib`

### Service Control / Pipes / Security

Same as before for SCM, `CreateNamedPipe`, IOCP, token SID checks — see prior inventory. Links:

- [CreateNamedPipe](https://learn.microsoft.com/en-us/windows/win32/api/winbase/nf-winbase-createnamedpipew)
- [StartServiceCtrlDispatcher](https://learn.microsoft.com/en-us/windows/win32/api/winsvc/nf-winsvc-startservicectrldispatchera)

---

## Deferred — Not Linked in v1 Binary

| Area | APIs | Milestone |
|------|------|-----------|
| ETW | `StartTrace`, `OpenTrace`, `ProcessTrace`, TDH | M2 — [20](20-etw-integration.md) |
| WMI | MI_Session_Subscribe, etc. | M3 — [22](22-wmi-integration.md) |

---

## R3 — Inventory Engine (ADR-011)

Observation-only. Linked as domains ship. Primary APIs:

| Domain | Primary APIs |
|--------|----------------|
| Services | `OpenSCManagerW`, `EnumServicesStatusExW`, `OpenServiceW`, `QueryServiceConfigW`, `QueryServiceConfig2W` |
| Drivers | Same SCM APIs with `SERVICE_DRIVER` (SCM subset; not Driver Store) |
| Software | `RegOpenKeyExW` / `RegEnumKeyExW` on HKLM Uninstall (+ WOW6432Node); HKCU/Store omitted |
| USB | `SetupDiGetClassDevsW` enumerator `USB` + `SetupDiGetDeviceInstanceIdW`; fallback `CM_Get_Device_IDW` |
| PCI | Same SetupAPI pattern with enumerator `PCI` (membership); GPU PCIe link stays Health enrichment |
| Displays | SetupAPI class `Monitor` via `SetupDiClassGuidsFromNameW` + `SetupDiGetClassDevsW`; description fallback `EnumDisplayDevicesW` |
| Audio | SetupAPI class `Media` (no fallback) |
| Bluetooth | SetupAPI class `Bluetooth`; empty → `unsupported` |
| Printers | `EnumPrintersW` (`PRINTER_ENUM_LOCAL \| PRINTER_ENUM_CONNECTIONS`), level 2, read-only |
| Battery | SetupAPI class `Battery` + `IOCTL_BATTERY_QUERY_*` via `GUID_DEVINTERFACE_BATTERY`; fallback `GetSystemPowerStatus` (`partial`, id `system_power`) |
| Motherboard | `GetSystemFirmwareTable('RSMB')` shared helper; SMBIOS Type 2 (Baseboard Information); singleton id `motherboard` |
| Bios | `GetSystemFirmwareTable('RSMB')` shared helper; SMBIOS Type 0 (BIOS Information); singleton id `bios` |
| Cpu | Registry `ProcessorNameString` + `GetLogicalProcessorInformationEx` (topology/cache) + `__cpuid` (vendor/instruction set); singleton id `cpu`; same identity patterns as `collectors/system_overview_info.cpp` `EnrichCpuOverview` (no merge with Health) |
| MemoryModules | `GetSystemFirmwareTable('RSMB')` shared helper; SMBIOS Type 17 (Memory Device) per slot; id = Device Locator string |
| Storage | `SetupDiGetClassDevsW`/`SetupDiEnumDeviceInterfaces` via `GUID_DEVINTERFACE_DISK` + `\\.\PhysicalDriveN` + `IOCTL_STORAGE_QUERY_PROPERTY` / `IOCTL_STORAGE_GET_DEVICE_NUMBER` / `IOCTL_DISK_GET_LENGTH_INFO` / `IOCTL_DISK_GET_DRIVE_GEOMETRY_EX` / `IOCTL_DISK_GET_DRIVE_LAYOUT_EX`; identity only, not live SMART telemetry |
| NetworkAdapters | `GetAdaptersAddresses` primary; Network Adapters class registry (`NetCfgInstanceId` match) for driver provider/version/date enrichment only; id = AdapterName GUID string |

See [ADR-011](decisions/ADR-011-inventory-engine.md) for full domain catalog, fallbacks, and permissions.

---

## 1.6 — Crash history ([43](43-crash-history.md))

| Function | Purpose | Reference |
|----------|---------|-----------|
| `EvtQuery` with an XPath filter (`timediff`, provider + Event ID) and `EvtQueryReverseDirection` | Crash events of the last days, newest first | [EvtQuery](https://learn.microsoft.com/en-us/windows/win32/api/winevt/nf-winevt-evtquery) |
| `GetFileVersionInfoSizeW` / `GetFileVersionInfoW` / `VerQueryValueW` | Publisher (`CompanyName`) of the file an app crashed in | [GetFileVersionInfoW](https://learn.microsoft.com/en-us/windows/win32/api/winver/nf-winver-getfileversioninfow) |
| `GetDriveTypeW` | Read version resources on local fixed drives only (never a network path) | [GetDriveTypeW](https://learn.microsoft.com/en-us/windows/win32/api/fileapi/nf-fileapi-getdrivetypew) |

---

## Metric history ([44](44-metric-history.md))

| Function | Purpose | Reference |
|----------|---------|-----------|
| `sqlite3_*` from `winsqlite3.dll` (loaded on first use) | The history file | [SQLite in Windows](https://learn.microsoft.com/windows/apps/develop/data-access/sqlite-data-access) |
| `WTSQuerySessionInformationW` (`WTSUserName`, `WTSDomainName`), `LookupAccountNameW` | The user of a Windows session | [WTSQuerySessionInformationW](https://learn.microsoft.com/windows/win32/api/wtsapi32/nf-wtsapi32-wtsquerysessioninformationw) |
| `SERVICE_CONTROL_SESSIONCHANGE` | Sign-in and sign-out | [HandlerEx](https://learn.microsoft.com/windows/win32/api/winsvc/nc-winsvc-lphandler_function_ex) |
| `ImpersonateNamedPipeClient`, `OpenThreadToken`, `GetTokenInformation` | Which user asks for the history | [ImpersonateNamedPipeClient](https://learn.microsoft.com/windows/win32/api/namedpipeapi/nf-namedpipeapi-impersonatenamedpipeclient) |
| `GetNamedSecurityInfoW`, `SetNamedSecurityInfoW` | Owner and access list of Pulse's own `history` folder | [SetNamedSecurityInfoW](https://learn.microsoft.com/windows/win32/api/aclapi/nf-aclapi-setnamedsecurityinfow) |
| `EvtQuery` for Kernel-General 12/13 and Kernel-Power 42/107/506/507 | When the PC was off or asleep | [EvtQuery](https://learn.microsoft.com/windows/win32/api/winevt/nf-winevt-evtquery) |
| `EnumServicesStatusExW`, `QueryServiceConfigW` | Program file of a service whose process Windows protects, for its icon | [QueryServiceConfigW](https://learn.microsoft.com/windows/win32/api/winsvc/nf-winsvc-queryserviceconfigw) |

The app finds the icon of a recorded app with `EnumProcesses`, `QueryFullProcessImageNameW` and the *App Paths* registry key (`RegGetValueW`, read only).

---

## Explicitly Never Used

Hooks, injection, remote thread, registry writes, undocumented Nt* for collection, legacy `ReadEventLog` as primary path.

---

## Related Documents

- [21 — Event Viewer Integration](21-event-viewer-integration.md)
