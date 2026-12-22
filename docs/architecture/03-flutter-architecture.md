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

- Virtualized list; Level **1 only** in rows
- Detail pane: Level 2; Level 3 on expand → `GetEvent` (may trigger lazy raw fetch)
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

Dark-mode-first; whitespace; minimal icons; no clutter. Light mode later.

---

## v1 Screens

| Screen | Purpose |
|--------|---------|
| Timeline | Primary |
| Event Detail | Side panel Level 2 / 3 |
| Settings | Service status, enabled channels (display) |
| About | Version |

No multi-source dashboards.

---

## Related Documents

- [05 — IPC](05-ipc.md)
- [11 — Threading](11-threading.md)
- [ADR-008](decisions/ADR-008-hot-cold-live-queues.md)
