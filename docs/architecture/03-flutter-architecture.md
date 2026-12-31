# 03 — Flutter Architecture

## Purpose

Structure of PulseApp for **v1**: Event Log timeline over named-pipe IPC.

---

## Technology Stack

| Component | Choice |
|-----------|--------|
| Framework | Flutter Desktop (Windows) |
| Language | Dart 3.x |
| IPC | Named pipe via FFI/`win32` on a **dedicated I/O isolate** |
| Serialization | Protobuf (generated) |
| State | Immutable models + controllers / streams |

---

## Critical Rule: I/O Isolate

**Never** call synchronous `ReadFile` / `WriteFile` FFI on the UI isolate.

```mermaid
flowchart LR
  UI[UIIsolate] -->|"commands / events via ports"| IO[IOIsolate]
  IO -->|"CreateFile ReadFile WriteFile"| Pipe[NamedPipe]
  IO -->|"decoded Envelope"| UI
```

| Isolate | Owns |
|---------|------|
| UI | Widgets, controllers, 60 FPS |
| I/O | Pipe connect, framing, Protobuf encode/decode, reconnect |

If IPC work is placed on the UI isolate, the architecture is non-compliant.

The I/O isolate polls the pipe every 16 ms and reads until it is empty, in chunks of the service's 64 KB pipe buffer. The service cannot write the rest of a long reply until the client has read the part before it, so one small read per poll would set the speed of every reply. One poll stops after two frames of the maximum size, so commands from the UI isolate are never held up for long.

---

## Layers

```
presentation/   → application/ → ipc/ → models/ + generated/
```

Same folder layout as previously documented under `apps/pulse_app/lib/`. Settings UI in v1 is minimal: connection status, channel list (read-only from health), About.

---

## Timeline UI

- A sentence, a chart of the window, the events and the apps of the moment, and the time bar ([45](45-time-bar.md))
- Virtualized list; Level **1 only** in rows
- An event opens in place: Level 2; Level 3 on expand → `GetEvent` (may trigger lazy raw fetch)
- Debounced search/filter (simple server filters in v1; FTS optional later)
- Connection StatusBar with human errors

---

## State / Connection

```
Disconnected → Connecting → Connected
            ↘ Error → Reconnecting (backoff)
```

On reconnect: `QueryRange` gap fill from last seen timestamp, then `SubscribeLive`.

IPC connectivity (`PulseIpcClient`) is separate from Windows SCM state (`ServiceLifecycleController`):

| Layer | States | Role |
|-------|--------|------|
| IPC | disconnected / connecting / connected / error | Named-pipe session |
| SCM | not installed / stopped / start_pending / stop_pending / running / unknown | PulseService lifecycle |

Offline Timeline / Health / Diagnostics share `ServiceOfflineRecovery` (Start / Repair CTA). Diagnostics also exposes Start / Stop / Restart with explicit UAC elevation via `PulseService.exe --start|--stop|--restart|--install-start`.

---

## Theme

Dark and light, whitespace, few icons, no clutter. See [31 — UI design system](31-ui-design-system.md).

---

## Screens

The pages stand by name in one row at the top (`PulseTopBar`); those that do not fit move into *More*.

`ShellPageStack` builds a page when it is opened for the first time and keeps it from then on, so search texts and scroll positions stay. A page can therefore not listen before it was opened. What leads to a page leaves its wish in `ShellNavigation` or `HealthNavigation`, and the page takes it after its first frame. Work that must run without the page, such as the live readings (`LiveHealthRecorder`), belongs in a controller.

### Memory

Ten seconds after the start, on the Timeline, median of three runs on one PC (2026-12-30, Flutter 3.50.4, release build):

| Build | Working set | Task Manager |
|-------|-------------|--------------|
| All nine pages built at the start | 144 MB | 86 MB |
| Pages built when they are opened | 133 MB | 75 MB |

The live readings take about 5 MB of that. Each page that is opened adds its share again.

| Screen | Purpose |
|--------|---------|
| Timeline | Primary: what Windows reported, next to what the PC was doing |
| Crashes | Crash events grouped by cause ([43](43-crash-history.md)) |
| System Health | Five resources and who uses them, now or at a picked moment |
| History | The last seven days ([44](44-metric-history.md), [45](45-time-bar.md)) |
| Inventory | What the PC consists of ([39](39-inventory-engine-r3.md)) |
| Reports | Files with chosen content |
| Diagnostics | State of Pulse and PulseService |
| Assistant | Questions to a model on this PC ([ADR-013](decisions/ADR-013-remove-pulsemcp.md)) |
| Settings | Preferences, privacy, updates, About |

---

## Related Documents

- [05 — IPC](05-ipc.md)
- [11 — Threading](11-threading.md)
- [ADR-008](decisions/ADR-008-hot-cold-live-queues.md)
