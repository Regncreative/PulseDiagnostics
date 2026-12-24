# 05 — IPC Design

## Purpose

IPC between PulseApp and PulseService. **Never HTTP** (AGENTS.md).

---

## Transport

| Property | Value |
|----------|-------|
| Pipe | `\\.\pipe\PulseService` |
| Mode | Byte stream + app framing |
| Max instances | 4 |
| Max frame payload | **2 MB** (not 16 MB) |

Named pipes + Protobuf remain the locked choice ([ADR-003](decisions/ADR-003-named-pipe-ipc.md)).

---

## Pipe SDDL (Required)

Use an explicit SDDL when creating the pipe. v1 baseline:

```
D:(A;;GA;;;SY)(A;;GA;;;LS)(A;;GRGW;;;BA)(A;;GRGW;;;BU)
```

| ACE | Meaning |
|-----|---------|
| SY | SYSTEM — full |
| LS | LocalService — full |
| BA | Administrators — read/write |
| BU | Users — read/write (local interactive clients) |

**Rules:**

- Deny network logon classes if tightening later
- After connect: optional `ImpersonateNamedPipeClient` → read SID → `RevertToSelf` (never run work while impersonating)
- Test with a **standard (non-admin) user** before release

Refine SDDL only via ADR if lockdown environments require it.

---

## Framing

```
Magic 4 bytes "PULS" (0x50554C53) | Length uint32 LE | Protobuf Envelope
```

Reject frames over 2 MB; close connection.

PulseService keeps its own replies below that (`service/pulse_service/src/ipc/reply_frame.cpp`):

- A `TimelineSnapshot` that is too large loses its oldest events. `requested_limit` then holds the number of events sent, so that the app sees where the snapshot was cut off and does not take it for the whole log.
- Any other reply that is too large is answered with an `ErrorResponse`. A request never stays without an answer.

---

## Envelope

Same envelope pattern as before (`ClientHello`, `ServerHello`, live subscribe, query range, get event, health, errors). Protocol version **1**.

Live pushes: `request_id = 0`, `LiveEventBatch` of **summaries** (Level 1 fields).

`GetEvent` returns Level 1+2; Level 3 included when available (lazy raw may be empty with `raw_pending` / fetch-on-demand semantics — see event model).

---

## Live Delivery (P0)

**Server side:** each accepted connection owns a **bounded live queue** (default capacity 1000 summaries).

- Ingest **never** writes the pipe; it only `try_push` to connection queues
- IPC worker drains queues and writes frames
- On overflow: drop oldest for **that** connection; increment `live_dropped`; surface in health / UI

**No shared ring consumer head.**

---

## Backpressure & Reconnect

| Condition | Behavior |
|-----------|----------|
| Slow client | Per-connection drops; ingest unaffected |
| Disconnect | Destroy connection queue |
| Reconnect | `SubscribeLive`, then gap fill via `QueryRange`, so nothing falls between the two |

---

## Flutter Client

`PulseIpcClient` runs entirely on the **I/O isolate** ([03](03-flutter-architecture.md), [11](11-threading.md)).

### Diagnostics counters (Phase 5)

`GetDiagnosticsSnapshot` includes cumulative IPC message/byte counters and rates (messages/sec, bytes/sec) derived from framed pipe I/O. Client ping RTT and reconnect history remain Flutter-owned (`IpcStatus` + ring buffer). See [29 — System Health quality](29-system-health-quality-milestone.md) Phase 5.

### Timeline snapshot of one log

`GetTimelineSnapshot { limit, channel, single_channel }` (Envelope field 20) → `TimelineSnapshot` (field 21), at most 500 events.

| `channel` | `single_channel` false or absent | `single_channel` true |
|---|---|---|
| `""`, `*`, `Diagnostics` | Every followed log, each with a share of `limit` | Refused, code 2: names no log |
| `System` | Every followed log, each with a share of `limit` | `System` alone, up to `limit` |
| Another followed log | That log alone, up to `limit` | The same |
| A log Pulse does not follow | Refused, code 2 ([ADR-016](decisions/ADR-016-user-selected-event-log-channels.md) 5a) | The same |

`TimelineSnapshot.channel` says what was read: the name of one log, or all of them, comma-separated.

The protocol version stays 1, and either side may be older:

- **Older app:** never sends `single_channel`, so `System` keeps meaning every followed log.
- **Older service:** skips the unknown field and answers `System` with every followed log. An app that needs one log alone must therefore compare `TimelineSnapshot.channel` with the name it asked for, and not take a shared answer for that log's newest events. Every service since 0.1.0 fills that field.

**A time range** (`from_unix_ms`, `to_unix_ms`, 0 = no bound) returns the newest events of that time from the same logs, with `problems_only` only warnings, errors and critical events. The reply repeats the range, which an older service does not, and `truncated` says that the oldest events of it are missing.

### Metric history

| Request | Reply | Envelope fields |
|---------|-------|-----------------|
| `GetMetricHistory { from, to, max_points, include_power_periods }` | `MetricHistory` | 45, 46 |
| `GetMinuteApps { minute }` | `MinuteApps`, filtered for the user of the pipe client | 47, 48 |
| `GetMetricRecording`, `SetMetricRecording { enabled, delete_history }` | `MetricRecording` | 49, 50, 51 |

At most 10080 points, one for each minute of a week. An older service answers "Unsupported message". See [44 — Metric history](44-metric-history.md).

### Crash history (1.6)

`GetCrashHistory { days }` (Envelope field 39) → `CrashHistory` (field 40): crash events of the last 1–90 days, grouped by cause and explained by the service. A service older than the client answers "Unsupported message". See [43 — Crash history](43-crash-history.md).

---

## Related Documents

- [03 — Flutter](03-flutter-architecture.md)
- [07 — Timeline](07-timeline-engine.md)
- [ADR-008](decisions/ADR-008-hot-cold-live-queues.md)
- [29 — System Health quality](29-system-health-quality-milestone.md)
