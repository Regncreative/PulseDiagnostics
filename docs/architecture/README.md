# Pulse v1 Architecture

Professional architecture documentation for Pulse — a read-only Windows diagnostics platform.

**Status:** Living architecture — product code in tree; remaining work follows frozen [34-engineering-roadmap.md](34-engineering-roadmap.md)

**Windows baseline:** Windows 10 version 1809 (October 2018 Update) and later, Windows 11

**v1 objective:** Prove a stable end-to-end pipeline:

```
Windows Event Log → Collector → IPC → Timeline → Human-readable events
```

Priorities: **simplicity, responsiveness, maintainability** over feature count.

---

## What This Is

This folder is the single source of truth for Pulse technical decisions. Every future implementation must align with these documents and the product constitution in [AGENTS.md](../../AGENTS.md).

Each feature should answer: **"What is Windows doing right now?"**

---

## Reading Order

| # | Document | Topic |
|---|----------|-------|
| 01 | [System Overview](01-system-overview.md) | Processes, trust boundaries, v1 scope |
| 02 | [Module Boundaries](02-module-boundaries.md) | Collector modules, dependency rules |
| 03 | [Flutter Architecture](03-flutter-architecture.md) | UI layers, I/O isolate, timeline |
| 04 | [Native Service](04-native-service.md) | SCM lifecycle, accounts |
| 05 | [IPC Design](05-ipc.md) | Named pipes, Protobuf, SDDL |
| 06 | [Event Engine](06-event-engine.md) | Hot-path ingest (Event Log only) |
| 07 | [Timeline Engine](07-timeline-engine.md) | Queries, per-connection live queues |
| 08 | [Data Flow](08-data-flow.md) | End-to-end Event Log path |
| 09 | [Event Model](09-event-model.md) | Canonical `PulseEvent` |
| 10 | [Storage](10-storage.md) | Summary cache + async SQLite |
| 11 | [Threading](11-threading.md) | MPSC, pull adapter, I/O isolate |
| 12 | [Error Handling](12-error-handling.md) | Explain, recover, log |
| 13 | [Logging](13-logging.md) | Structured JSON logs |
| 14 | [Plugins (Future)](14-plugins-future.md) | Deferred — not in v1 |
| 15 | [Folder Structure](15-folder-structure.md) | Monorepo layout |
| 16 | [Build System](16-build-system.md) | CMake, Flutter, Protobuf |
| 17 | [Development Workflow](17-development-workflow.md) | Local run, commits |
| 18 | [Testing](18-testing.md) | Unit, integration, fixtures |
| 19 | [Windows APIs](19-windows-apis.md) | v1 API inventory |
| 20 | [ETW Integration](20-etw-integration.md) | **Future milestone** |
| 21 | [Event Viewer Integration](21-event-viewer-integration.md) | **v1 primary source** |
| 22 | [WMI Integration](22-wmi-integration.md) | **Future milestone** |
| 23 | [Architecture Review](23-architecture-review.md) | Review (P0s accepted) |
| 24 | [Health Metrics vs Task Manager](24-health-metrics-task-manager.md) | System Health counter alignment |
| 25 | [Release Packaging](25-beta-release.md) | Installer + payload zip + fresh-machine checklist |
| 26 | [Windows Runtime Dependencies](26-windows-runtime-deps.md) | VC++ CRT / VCRUNTIME140_1.dll |
| 27 | [Service crash: client thread](27-service-crash-client-thread.md) | SCM `0xc0000409` / joinable `std::thread` |
| 28 | [TM App grouping roadmap](28-task-manager-app-grouping.md) | Apps tree without changing PID inventory |
| 29 | [System Health quality milestone](29-system-health-quality-milestone.md) | Phased GPU/Network/Hardware/Timeline/Diagnostics quality |
| 30 | [Health validation methodology](30-health-validation.md) | TM / RM / PerfMon / SI comparison matrix |
| 31 | [UI design system](31-ui-design-system.md) | ThemeExtension, accents, PulseSection, PulseThemeScope |
| 32 | [UX / UI redesign milestone](32-ux-redesign-milestone.md) | Themes, Settings, Reports, Health sections, command palette |
| 33 | [PulseMCP product & API](33-mcp-bridge.md) | Historical — removed in 1.3 ([ADR-013](decisions/ADR-013-remove-pulsemcp.md)) |
| 34 | [Engineering roadmap (remaining)](34-engineering-roadmap.md) | **Frozen** R0–R17; theme redesign excluded; ADR to change |
| 35 | [Product stability (R1)](35-product-stability.md) | Budgets, diagnostics, soak — **Wave A closed** |
| 36 | [Timeline Intelligence (R2)](36-timeline-intelligence-r2.md) | Flagship Timeline plan — incidents, RCA, details, export |
| 37 | [Timeline correlation rules](37-timeline-correlation-rules.md) | Documented Event ID correlation / RCA rules |
| 38 | [Intelligence rule inventory](38-timeline-intelligence-rules-inventory.md) | Pre-R2 38 → R2 **68** catalog |
| 39 | [Inventory Engine (R3) plan](39-inventory-engine-r3.md) | Approved — ADR-011 Accepted; implementation in progress |
| 40 | [Portable ZIP vs Windows Service](40-portable-vs-service.md) | FAQ — ZIP is not a true portable SKU; PulseService required |
| 41 | [Store packaged PulseService](41-store-packaged-service.md) | MSIX desktop6:Service vs classic Inno SCM |
| 42 | [Background tray & alerts](background-tray-and-alerts.md) | Tray lifecycle, hide-on-close, local notifications |
| 43 | [Crash history](43-crash-history.md) | Crashes page: crash events grouped by cause and explained (Event Log only) |
| 44 | [Metric history](44-metric-history.md) | PulseService records a week of use, one row a minute; who may see it |
| 45 | [Time bar](45-time-bar.md) | The picked moment in Timeline, System Health and History |
| 46 | [Reports](46-reports.md) | What a report holds, the preview, PDF/HTML/CSV/JSON, masking, limits |
| 47 | [Diagnostics](47-diagnostics.md) | Whether Pulse itself works: four steps, its limits, words shared with the report |
| 48 | [Assistant](48-assistant.md) | Questions answered by a local model, and what was read for each answer |
| 49 | [Settings](49-settings.md) | Seven parts, everything Pulse keeps, what each reset forgets |

**Architecture Decision Records:** [decisions/](decisions/)

---

## Locked v1 Decisions

| Area | Decision |
|------|----------|
| Backend | C++20 / MSVC |
| Process model | Windows Service + Flutter Desktop client |
| IPC | Named pipe `\\.\pipe\PulseService` + length-prefixed Protobuf |
| UI pipe I/O | Dedicated Dart **I/O isolate** (never sync FFI on UI isolate) |
| v1 data source | **Windows Event Log only** (Wevtapi pull) |
| Live delivery | **Per-connection queues** (no shared ring consumer head) |
| Persist | **Async SQLite writer** (hot path never waits on disk) |
| Level 3 raw | **Lazy** (not on critical path; optional on disk) |
| Enrichment rules | **Embedded defaults** + optional ProgramData overrides |
| ETW / WMI / Plugins | Documented as **future milestones** — not in v1 execution |

See [decisions/](decisions/) for ADRs (including ADR-007 / ADR-008).

---

## Non-Goals (v1)

- No ETW, WMI, or plugin runtime
- No cloud, login, telemetry, or analytics
- No process injection, hooks, patches, or security bypass
- No antivirus / cleaner / optimizer features
- No HTTP for local UI↔service communication
- No Analytic/Debug Event Log channel subscriptions (API limitation)
- No FTS5 requirement on day one (simple filters first; FTS optional later)

---

## Information Hierarchy

1. **Level 1 — Human:** "Windows restarted Explorer."
2. **Level 2 — Technical:** "explorer.exe crashed (Exception code 0xC0000005)."
3. **Level 3 — Raw:** Complete event XML (loaded on demand)

Never expose technical information first.

---

## Future Milestones (Not v1)

| Milestone | Scope |
|-----------|--------|
| M2 | ETW consumer (see [20](20-etw-integration.md)) |
| M3 | WMI indications (see [22](22-wmi-integration.md)) — no `WITHIN` process polling |
| M4 | Out-of-process plugins (see [14](14-plugins-future.md)) |
| MCP | Removed in 1.3 — local Assistant only ([ADR-013](decisions/ADR-013-remove-pulsemcp.md)) |
| Later | Timeline replay, export, registry/file/network engines |

---

## How to Use These Docs

**Before implementing:** Read 01–05, then 06–11, then [21 — Event Viewer](21-event-viewer-integration.md).

**When proposing a change:** Write a new ADR before changing locked decisions.
