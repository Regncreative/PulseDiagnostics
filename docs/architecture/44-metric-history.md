# 44 — Metric history

**Status:** Implemented, unreleased. Decided in [ADR-018](decisions/ADR-018-time-bar-and-metric-history.md), part A. The pages that show it are in [45](45-time-bar.md).

**Question it answers:** "What was using the PC yesterday at 21:40?"

---

## Architecture

```
MetricSampler (metrics/)        the only caller of the health collector
   │ every 1 s while a client shows live values, else every 10 s
   ├─► HealthUpdate ──► live clients
   └─► MetricSample ─► MetricRecorder (metrics/), own thread
                          MinuteAggregator   samples → one MinuteRecord a minute
                          SignInTracker      Windows session → sign-in
                          MetricHistoryStore (storage/)  metrics.db, winsqlite3.dll
                                │
App ─ GetMetricHistory ─────────┤ totals, at most max_points points
    ─ GetMinuteApps ────────────┤ apps of one minute, filtered for the user who asks
    ─ Get/SetMetricRecording ───┘ on or off, size, problem, delete
```

`GetMetricHistory` can also ask for the times in which the PC was off or asleep. `PowerHistoryCollector` reads them from the System log; they are never stored.

## Responsibilities

| Module | Does |
|--------|------|
| `metrics/metric_sampler` | Takes samples at the rate somebody needs, hands them to clients and recorder |
| `metrics/minute_aggregator` | Averages and maxima of a minute; the 8 apps that used the most of each resource; no value across a gap of more than 30 s |
| `metrics/sign_in_tracker` | Numbers sign-ins, because Windows reuses session IDs |
| `metrics/metric_recorder` | Writes once a minute, finds the owner of a sign-in, removes what is older than 7 days, tries again every 10 minutes after a failure |
| `storage/metric_history_store` | The SQLite file: schema, points for a range, apps as one user may see them |
| `windows/protected_folder` | Creates and checks the closed folder |
| `ipc/metric_history_mapper` | Checks requests, converts to messages |

## What is stored

One row a minute with the average and maximum of processor, memory, disk, network and graphics card, and the averages of the apps that used the most. An app is an executable name in one sign-in, all its processes added up.

**Never stored:** window titles, file paths, command lines, websites, addresses, or anything the user typed or opened.

`%ProgramData%\Pulse\history\metrics.db`, SQLite in WAL mode with `synchronous=FULL`, at most 64 MB. The schema is in ADR-018 A3. Two more files can stand beside it: `recording.off` when recording is turned off, and `metrics-damaged.db` when an older file could not be read.

Uninstalling Pulse deletes the folder. The Microsoft Store runs no uninstall step of Pulse, so there *Delete history* in Settings does it before.

## Who can see it

- The folder belongs to PulseService. Its access list names LocalService, SYSTEM and Administrators, is checked at every start, and without it nothing is recorded.
- Totals and the apps of Windows and services go to everyone. Other apps are named only to the user who ran them; everybody else gets their sum. PulseService decides that from the security identifier (SID) of the pipe client.
- A sign-in without a known user is treated like another user's.

## Public API

| Layer | API |
|-------|-----|
| IPC | `GetMetricHistory` → `MetricHistory`; `GetMinuteApps` → `MinuteApps`; `GetMetricRecording`, `SetMetricRecording` → `MetricRecording` (Envelope fields 45–51); time range and `problems_only` in `GetTimelineSnapshot` |
| C++ | `MetricSampler`, `MetricRecorder`, `MetricHistoryStore`, `MinuteAggregator`, `SignInTracker`, `PowerHistoryCollector::Collect`, `ToPowerPeriods`, `EnsureProtectedFolder` |
| Dart | `PulseIpcClient.getMetricHistory`, `getMinuteApps`, `getMetricRecording`, `setMetricRecording`; `MetricRecordingController` |

An older PulseService answers "Unsupported message". The app then asks to update PulseService and shows live values only.

## Example

```
GetMetricHistory { from: 09:00, to: 11:00, max_points: 60 }
→ MetricHistory { minutes_per_point: 2, points: [ { start: 09:00, cpu: 124, cpu_max: 610, … }, … ] }
```

`cpu: 124` is 12.4 %. A missing minute has no point, and a value Windows did not report is absent. Neither is ever 0.

For development, a console service records only when it is told where:

```
PulseService.exe --console --pipe \\.\pipe\PulseServiceTest --history D:\temp\pulse-history
```

## When it fails

| Problem | What happens |
|---------|--------------|
| `winsqlite3.dll` missing | No history. Live values work |
| Folder cannot be closed to other users | No recording. Privacy settings say why |
| Disk full, file not writable | Pause, next attempt after 10 minutes. What is recorded stays readable |
| Damaged file | Renamed, a new one starts. The renamed file is deleted with the history, or after 7 days |

Live values never wait for the recorder.

## Tests

`minute_aggregator_tests`, `metric_history_store_tests`, `metric_recorder_tests` (with sign-ins and two users), `metric_history_mapper_tests`, `power_periods_tests`, `protected_folder_tests`, `reply_frame_tests`, `pulse_wire_tests`; in the app `wire_test`, `metric_recording_test`.

## Limitations

- Processor values recorded by 1.7 and earlier are higher than later ones, because they grew with the clock speed ([24](24-health-metrics-task-manager.md)). They are not converted: the clock speed was not recorded.
- Nothing from before the installation or while PulseService is stopped.
- One value a minute: a drop of a few seconds shows only in the maximum.
- An app that uses little of everything is not stored by name.
- A shutdown with fast startup is logged by Windows as sleep, so Pulse says *asleep or off*.

## Future improvements

1. Recorded values in reports and exports, through the masking of `features/privacy`.
2. The history as a tool of the Assistant.

## References

- [SQLite in Windows](https://learn.microsoft.com/windows/apps/develop/data-access/sqlite-data-access), [WAL](https://www.sqlite.org/wal.html)
- More in [ADR-018](decisions/ADR-018-time-bar-and-metric-history.md) and [19 — Windows APIs](19-windows-apis.md)
