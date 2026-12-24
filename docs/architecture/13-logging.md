# 13 — Logging Strategy

## Purpose

Structured JSON logs; no sensitive data; local only.

---

## Locations

| Component | Path |
|-----------|------|
| Service | `%ProgramData%\Pulse\logs\pulse-service-YYYY-MM-DD.jsonl` |
| App | `%LOCALAPPDATA%\Pulse\logs\pulse-app-YYYY-MM-DD.jsonl` |

## Schema

`timestamp`, `level`, `component`, `message`, optional `context`, `error_code`, `duration_ms`.

Levels: debug, info, warn, error, fatal. Default production: info.

## v1 Components

`ServiceCore`, `EventLogAdapter`, `Collector`, `Storage`, `IpcServer`, `PulseApp`.

No `EtwAdapter` / `WmiAdapter` loggers in v1 builds.

## Redaction

Never log secrets, full sensitive command lines, or Level 3 XML dumps in routine logs. Prefer `event_id` references.

## Rotation

One file per UTC day, kept for 14 days. The age comes from the date in the file name.

| Component | Limit | Old files are deleted |
|-----------|-------|-----------------------|
| Service | `kServiceLogRetention` in `logging/logger.hpp` | When the service starts and with the first line of a new day |
| App | `kAppLogRetentionDays` in `logging/app_log_file.dart` | When the app starts |

The service deletes only ordinary files directly in its log folder that are named exactly `pulse-service-YYYY-MM-DD.jsonl` with a valid date. Other files, subfolders, links and other reparse points stay. When a file cannot be deleted, the service logs it once, keeps running and tries again the next time.

---

## Related Documents

- [12 — Error Handling](12-error-handling.md)
