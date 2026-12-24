# 07 — Timeline Engine (Collector Queries)

## Purpose

Query and live subscription API over Event Log–sourced events. In v1 this is a **facade of the Collector**, not a heavy separate subsystem.

Phase 4 expands Timeline into a **diagnostics history** by querying multiple Event Log channels (still Wevtapi only — ADR-007). ETW Timeline ingest remains out of scope.

---

## Operations

### SubscribeLive

Register connection → attach empty live queue → receive `PulseEventSummary` batches.

Filter / search (Flutter client, R2 Timeline Intelligence): severity, channel/source, intelligence category, provider, Event ID, computer, process/PID (when present), date range, keyword, and case-insensitive full-text over message / XML (XML when loaded). See [36-timeline-intelligence-r2.md](36-timeline-intelligence-r2.md).

Live monitoring starts one `EvtSubscribe` per accessible diagnostics channel and fans events into the same per-connection queues.

### QueryRange / Snapshot

v1 milestone path: `GetTimelineSnapshot` → `EventLogCollector::CollectLatestMulti` across accessible diagnostics channels, merge newest-first, bound to `limit` (max 500).

With `single_channel` it reads one log alone through `EventLogCollector::CollectLatest`, `System` too, up to the same 500.

Per-channel fair share prevents one busy log from starving others. Inaccessible channels are skipped and logged; the snapshot fails only when **no** channel succeeds.

With `from_unix_ms` and `to_unix_ms` it reads a time range through `EventLogCollector::CollectRange`, on request only warnings and worse. The Timeline shows such a window (`TimelineWindowController`, 2 hours at first) and joins it with the live list below; `truncated` says that older events of the range did not fit. See [45](45-time-bar.md).

SQLite-backed cold-path QueryRange remains the longer-term design (newest-first pagination with opaque cursor; page size default 100).

### GetEvent / GetTimelineEventDetail

List rows carry Level 1+2 plus compact Wevtapi system metadata (task, opcode, keywords, PID, SID, activity IDs when present). **Raw Event XML** is Level 3 and is **lazy-loaded** via `GetTimelineEventDetail` (channel + record id) so 100k+ timelines stay memory-safe. The service answers it only for built-in and tracked channels ([ADR-016](decisions/ADR-016-user-selected-event-log-channels.md) 5a).

---

## Live + Historical Merge (UI)

1. `StartLiveMonitoring`, when the Timeline is the open page or notifications for critical events need it, and Live Monitoring is on in Settings. Always before the snapshot: the service sends only what Windows logs after it subscribed (`EvtSubscribeToFutureEvents`), so events logged between a snapshot and a later live start would never arrive
2. Initial snapshot (multi-channel diagnostics set; clients may still send `channel=System`), requested right behind it without waiting for the answer. The service handles the requests of a client in order, so live is on before it reads the logs. Waiting would let another request in between, such as the first health snapshot, which can take seconds
3. Live summaries that arrive while the snapshot loads are merged with it, newest first; later ones are prepended. Both dedupe by `event_id`
4. Scroll back with cursor (when QueryRange lands)
5. On reconnect, Retry and toolbar Refresh: the same steps. If live does not start, or stops while the snapshot loads, the session notes that the list lacks what came since, and step 6 loads it
6. Back on the Timeline after live monitoring was off (another page was open, or live did not start): `StartLiveMonitoring` first, then a snapshot of 500 events, the most the service returns, merged in newest first and deduped by `event_id`. Only events from the missed time are merged, so the list does not grow into the past. Live first, so no event falls between the two. The events stay on screen meanwhile. The service gives each log only a share of a snapshot (63 events with 8 logs), so each log is checked on its own: its oldest snapshot event must reach back before live stopped (minus a 5 s delivery margin). Otherwise the session notes a missed range for that log (`TimelineSessionController.missedRanges`). A failed catch-up notes one for every log
7. A missed range shows as one row in the list, above the first event older than what the list has completely, also under filters and search. A filter by log or date that rules out the missing events hides it. **Refresh** in that row (`loadMissedEvents`) reads each cut-off log alone (`single_channel`, [05](05-ipc.md)), up to the service's 500 events, and merges the events from the missed time. A service older than `single_channel` answers a request for `System` with every followed log; the session sees that in `TimelineSnapshot.channel`, judges the gap by each log's share, and keeps the row. The row goes when nothing is missing any more, or when the list ends above the gap. What one read cannot reach stays marked. A full reload (toolbar Refresh) keeps the row too if its snapshot does not cover the gap

---

## Ordering

| Context | Order |
|---------|-------|
| Global timeline | Newest first |
| Historical pages | Newest first |

---

## Performance

| Op | Target |
|----|--------|
| Snapshot ≤100 rows (warm) | Keep UI responsive; bound total events |
| GetTimelineEventDetail (raw XML) | Best-effort; may be slower than summary path |
| Live enqueue | Non-blocking from ingest |

Publisher metadata is cached in Wevt helpers so formatting does not dominate snapshot latency.

---

## R2 — Flagship Timeline (Event Log only)

Within Windows Event Log data (not ETW/WMI):

- Incident collapse for **documented** correlation rules (no clustering without a rule)
- Root-cause hints only from static documented rules (no AI)
- Bookmarks, pins, saved searches, event links, rich metadata badges
- Export preserving filters / marks / correlation groups
- Details: structured Wevtapi system fields + lazy raw Event XML
- Retention cap up to **100,000** in-memory events; `SliverList` virtualization
- Intelligence catalog: [38-timeline-intelligence-rules-inventory.md](38-timeline-intelligence-rules-inventory.md)

See [36-timeline-intelligence-r2.md](36-timeline-intelligence-r2.md).

**Wevtapi subscribe resume bookmarks:** deferred (explicit note; not required to close R2).

**Validation:** [archives/r2-validation-report-2026-08-02.md](archives/r2-validation-report-2026-08-02.md).

## Explicitly Out of v1 / Phase 4 / R2

- ETW as a Timeline source (Health may use ETW — ADR-009; Timeline does not)
- Cross-source correlation (Event Log ↔ ETW ↔ WMI) — later Observability Platform
- Process-centric story mode
- FTS5 requirement (optional later)
- Replay / session recording
- Fabricated incidents, correlations, or AI-generated explanations

---

## Related Documents

- [05 — IPC](05-ipc.md)
- [06 — Event Engine](06-event-engine.md)
- [08 — Data Flow](08-data-flow.md)
- [09 — Event Model](09-event-model.md)
- [36 — Timeline Intelligence R2](36-timeline-intelligence-r2.md)
- [37 — Timeline correlation rules](37-timeline-correlation-rules.md)
- [38 — Intelligence rule inventory](38-timeline-intelligence-rules-inventory.md)
- [archives/r2-validation-report-2026-08-02.md](archives/r2-validation-report-2026-08-02.md)
- [21 — Event Viewer Integration](21-event-viewer-integration.md)
- [29 — System Health quality milestone](29-system-health-quality-milestone.md)
