# ADR-018: Time bar interface and metric history

**Status:** **Accepted** (2026-12-24) by the maintainer after trying two trial builds. What *Validation* lists as open was to pass before the release; the maintainer released 1.7.0 on the same day without it

**Date:** 2026-12-23

**Supersedes in part:** [ADR-012](ADR-012-midnight-visual-identity.md) — D6 (shell) and D7 (page layouts). Its colors, typography, accent presets and token system stay.

**Amends:** [34-engineering-roadmap.md](../34-engineering-roadmap.md) — brings *Historical metrics* and the metric part of *Incident timeline* (R16) forward. R12 (durable Event Log storage) stays where it is.

**Builds on:** [ADR-004](ADR-004-storage-strategy.md), [ADR-008](ADR-008-hot-cold-live-queues.md), [ADR-009](ADR-009-health-network-etw.md), [ADR-016](ADR-016-user-selected-event-log-channels.md)

---

## Context

The maintainer reviewed three new directions as clickable mockups and chose the third, *time bar*. Its idea: a chart of the PC's past is the center of Pulse. The user picks a moment, and Pulse says what Windows reported and what was using the PC then.

It also answers four weaknesses of today's interface: charts have no written scale, System Health shows CPU, memory and GPU three times, chart colors change with the load, and heavy processes do not stand out in the list.

Pulse cannot show the past today:

| Today | Consequence |
|-------|-------------|
| The app keeps 300 samples per metric in memory, about 5 minutes (`historyLimit`, `health_view_models.dart`) | Closing Pulse loses them |
| PulseService samples only while a client asks for it (`HealthPushLoop`) | Nothing is known about the time when no window was open |
| `storage/storage.hpp` is a placeholder | No place to keep it. ADR-004 decided on SQLite, but no code exists |

Event Logs are different: Windows keeps them. Pulse reads past events from there and does not need its own copy for this ADR.

Constraints: read-only, local, no telemetry, near-zero idle CPU (AGENTS.md). PulseService runs as LocalService and serves every signed-in user.

---

## Decision

### Part A — PulseService records metrics

#### A1. One sampler

A new module, `MetricSampler`, takes over the sampling from `HealthPushLoop`. It becomes the only caller of the health collector, because rates are differences between two calls and a second caller would shorten them. Clients, `GetHealthSnapshot` and the recorder all receive its samples.

| State | Interval |
|-------|----------|
| A client shows live values | 1 s, as today |
| No client, recording on | 10 s |
| No client, recording off | no sampling, as today |

CPU time, disk and network bytes are running totals, so a 10-second sample is the true average of those 10 seconds, not a snapshot. Memory is a snapshot.

Cost, measured on one PC (12 logical processors, a local test build of PulseService 1.6.3, 55 s): **10.8 ms of CPU time per second at 1 Hz**, including sending the samples to a client. Every 10 s that is about 1 ms per second, or 0.1 % of one core. The finished recorder takes 1.7 ms per second, or 0.17 % (see *Validation*).

A comment in `HealthPushLoop` warns that sampling without a client under LocalService once raced the pipe code and contributed to service crashes. The crash itself was fixed ([27](../27-service-crash-client-thread.md)), but the case has not run since. The sampler therefore starts after the pipe is up, on its own thread, and *Validation* includes a long run.

#### A2. What is recorded

Once a minute:

- **Totals:** average and maximum of CPU, memory, disk, network and GPU.
- **Apps:** for each of the five, the 8 apps that used the most, with their averages. An app is one executable name in one sign-in, all its processes added up, as `AppGroupEngine` does. The rest is not stored by name; the app shows it as *Other apps* (total minus the listed ones).

**Never recorded:** window titles, file paths, command lines, websites, addresses, or anything the user typed or opened.

A missing value stays missing. If more than 30 s passed between two samples (sleep, a stopped service), the later one only sets a new baseline and the time between is a gap. No value is ever interpolated.

#### A3. Where

`%ProgramData%\Pulse\history\metrics.db`, SQLite in WAL mode, written by one dedicated thread (ADR-004, ADR-008). It is a separate file from the `pulse.db` planned for events: deleting the history deletes a file, and damage to one does not touch the other.

```sql
CREATE TABLE minute (              -- one row per recorded minute
    minute_utc INTEGER PRIMARY KEY,
    cpu INTEGER,  cpu_max INTEGER,     -- 0.1 %
    memory INTEGER, memory_max INTEGER,-- MB
    disk INTEGER, disk_max INTEGER,    -- bytes/s
    net INTEGER,  net_max INTEGER,     -- bytes/s
    gpu INTEGER,  gpu_max INTEGER      -- 0.1 %
);
CREATE TABLE sign_in (             -- see A5
    id INTEGER PRIMARY KEY,
    owner_sid TEXT                     -- NULL while unknown
);
CREATE TABLE app (
    id INTEGER PRIMARY KEY,
    executable TEXT NOT NULL,          -- "blender.exe"
    sign_in INTEGER NOT NULL,          -- 0: Windows and services
    UNIQUE (executable, sign_in)
);
CREATE TABLE app_minute (
    minute_utc INTEGER, app INTEGER,
    cpu INTEGER, memory INTEGER, disk INTEGER, net INTEGER, gpu INTEGER,
    PRIMARY KEY (minute_utc, app)
) WITHOUT ROWID;
```

- **Commit every minute with `synchronous=FULL`.** The minutes just before a blue screen are the ones people look for. At most the unfinished minute is lost.
- **Size:** a week of simulated data with this schema takes 3.4 MB with 12 apps a minute and 10.2 MB with 40, the most A2 allows, on a PC that is never off. `max_page_count` caps the file at 64 MB.
- **SQLite** is the copy that is part of Windows, `winsqlite3.dll`, with the header and import library of the Windows SDK. Microsoft keeps it up to date, so Pulse carries no copy of its own and needs no release for a fix in SQLite. It is loaded on first use, like `wlanapi.dll`: without it only the history is missing. Older supported versions of Windows 10 have an SQLite without `STRICT` tables, so the schema does not use them.

#### A4. How long, and the user's control

- **7 days**, purged every hour. `secure_delete` overwrites removed rows.
- **On by default**, because a history that starts after the problem is of no use. The first start after the update shows a notice that says what is kept, for how long and that it stays on this PC, with *Turn off* next to *OK*.
- *Settings > Privacy > History*: on or off, the size of the file, and *Delete history*. Turning it off also asks whether to delete what exists.
- Uninstalling Pulse deletes the history. The Store edition has no uninstall step of its own; there *Delete history* does it.
- The setting belongs to the PC, not to a user, and any user may turn it off or delete everything. The worst case is a lost week of measurements; the other way round, one user could force recording on another.
- Exports of recorded data go through the masking of `features/privacy`.

#### A5. Who may see it

Today every user on the PC can see all running processes in Pulse, as in Task Manager. A week of history is more than that: it would tell one family member which apps another one used, and when. Therefore:

- **Totals** and apps of Windows and services (session 0) are visible to everyone.
- **Other apps are named only to the user who ran them.** Everyone else sees their sum as *Other users' apps*.
- The service filters. The app never receives rows it may not show.
- **The file is closed to users.** `%ProgramData%\Pulse` gives *Users* read and write access through inheritance (checked on an installed test build of 1.6.3). `metrics.db` and its `-wal` and `-shm` files therefore live in their own folder, `history`, with a protected access list: LocalService, SYSTEM and Administrators. Because users may create folders there, the service checks owner and access list of `history` at every start, corrects them, and does not record if it cannot. Administrators can read every file on a PC, and Settings says so.

**Finding the owner.** LocalService cannot open the processes of a signed-in user, so it cannot ask a process for its user. It knows the session ID of every process (`SYSTEM_PROCESS_INFORMATION.SessionId`) and works with *sign-ins*: a session from the moment the service first sees it until the user signs out (`SERVICE_CONTROL_SESSIONCHANGE`). A session that already exists when the service starts counts as a new sign-in, because the service may have missed a change.

The service asks Windows for the user of the session (`WTSQuerySessionInformation`, `WTSUserName` and `WTSDomainName`, then `LookupAccountName`). For other sessions this needs the *Query Information* permission. The default access list of sessions (`DefaultSecurity` under `Terminal Server\WinStations`) grants it to LocalService; that a released service gets the answer is part of *Validation*. An unknown owner means nobody sees the names.

Who asks for the history is read from the pipe (`ImpersonateNamedPipeClient`, then the SID). The session of a pipe client is deliberately **not** used to find an owner: a program started with *Run as different user* runs in somebody else's session, and that person's past would be handed over.

#### A6. Protocol

Additive, protocol version stays 1. Numbers are assigned with the code.

| Message | Purpose |
|---------|---------|
| `GetMetricHistory` / `MetricHistory` | totals for a time range, at most `max_points` points. A point covering several minutes carries their average and their maximum, so spikes survive. On request also the times in which the PC was off or asleep, from the System log |
| `GetMinuteApps` / `MinuteApps` | the recorded apps of one minute, filtered by A5 |
| `GetMetricRecording`, `SetMetricRecording` / `MetricRecording` | on or off, since when, file size, last error; delete |
| `GetTimelineSnapshot`: time range and *problems only* | events around a moment, and the warnings and problems of a day. Without it, 500 events shared by all logs do not reach back a week. *Problems* are the levels warning, error and critical, which Windows can filter itself; the rules of Pulse change the importance of an event, not its level |

An older service answers with "unsupported message". History then says that PulseService must be updated, System Health shows the live 5 minutes, and the Timeline shows its list in full width, without chart and time bar.

#### A7. When it fails

| Problem | What happens |
|---------|--------------|
| Disk full, file not writable | Recording pauses, tries again every 10 minutes. History and Diagnostics show why and since when |
| Damaged file | It is renamed, a new one starts, the user is told that the older history could not be read. The renamed file is deleted with the history, and after 7 days at the latest |
| Clock changed | Rows are keyed by UTC minute. A minute that exists already is kept |

Live values never depend on the recorder.

### Part B — The interface

#### B1. What stays from Midnight

Near-black and light theme, lime as accent, Geist, the logo, severity colors with icons, tokens through `PulseThemeData`. Pulse must still look like Pulse. New: Geist Light (300) for large numbers, about 125 KB.

#### B2. Shell

The icon rail goes. One row at the top holds the logo, the pages **by name**, the connection state, search, theme and settings. The mockup showed Crashes, Inventory, Reports, Diagnose and Assistant as icons only; that is rejected, because an icon alone does not tell what a page is. Names that do not fit, at 1200 px width, with large text or in another language, move into a *More* menu. Shortcuts and page order stay.

#### B3. The picked moment

Timeline and System Health share one state: **now**, or a picked moment. The time bar at the bottom of both pages sets it: the last 24 hours as a strip, warnings and problems as marks, previous and next event, *Back to now*. Keyboard, with the focus on the time bar: arrows move one minute, Ctrl with arrows jumps between events, Escape goes back to now. Screen readers hear time and sentence. The other pages have no time bar.

| Page | Content |
|------|---------|
| Timeline | sentence, full-width chart, then two columns: *What Windows reported* and *What was using the graphics card* (or whichever resource is chosen) |
| System Health | five rows, one per resource: value, chart, who uses it; the open row lists more apps. Now and a picked moment look the same (first built as five columns for now, which did not hold up in use). *All apps and services* shows today's grouped list with heavy values marked by a bar |
| History | seven days, one row each. The opened day shows its events |
| Others | restyled in place, layout unchanged |

A picked moment in the past shows recorded data only. System Health then hides what is not recorded (cores, temperatures, disk health) and names its list *Apps that used the most*, never *All apps*.

#### B4. The sentence

Every page starts with one sentence about Windows. Fixed rules, first match wins:

1. The PC was off or asleep, if Windows logged it (Kernel-General 12/13; Kernel-Power 42/107, and 506/507 for Modern Standby). A gap without such an event is *Not recorded*, never *Off*. A shutdown with fast startup is logged as sleep, and Windows documents no way to tell them apart, so the text for sleep is *asleep or off*.
2. A problem or warning within two minutes: its title and time.
3. CPU, memory or GPU at 80 % or more: who used most of it.
4. Otherwise: all was quiet.

A load next to an event is a coincidence until an event proves more. The sentence says **while**, never **because**.

#### B5. Charts

- **One color per resource**, on every page. Load never changes it.

| | CPU | Memory | Disk | Network | GPU |
|---|---|---|---|---|---|
| Dark | `#33AEE0` | `#8D67F2` | `#C98A2B` | `#35BD94` | `#D63A70` |
| Light | `#0B84BD` | `#6D4AE0` | `#B06A00` | `#12957A` | `#A8124E` |

  Both sets were checked for color-blind separation and contrast. CPU and network in dark mode are slightly lighter than the checked band; every color also carries its name, so none has to be told apart by color alone.
- **The maximum is written on every chart.** CPU and GPU: 100 %. Memory: installed memory. Disk and network have no natural maximum that keeps everyday use visible, so they use fixed steps (10, 50, 200, 500 MB/s, 1, 2, 5, 10 GB/s; 10, 100 Mbps, 1, 2.5, 10 Gbps): the lowest step above the highest value of the last 7 days, the same on every page. Until step 3 has recorded them, the highest value of the 5 minutes in memory counts.
- Gaps stay empty and say why.
- Charts draw at most one point per pixel. Pages that are not on screen do not draw.

#### B6. Empty states

- **Just installed or updated:** "Pulse started recording at 14:05. The history fills up from here." The live chart works at once.
- **Recording is off:** says so, with a button to Settings.

---

## Order of work

Each step is its own pull request, and Pulse stays releasable after each one.

1. Prototype for *Validation*. Accept or change this ADR.
2. `MetricSampler`, no visible change.
3. Recorder, retention, access rules, protocol, the setting and the notice.
4. Shell with page names, resource colors, chart scales.
5. System Health.
6. Timeline with the time bar, then History.
7. README pictures, Store listing, user guide.

Steps 4 and 5 need no recorded data. The time bar appears with step 6, not before: a bar that only knows 5 minutes would promise too much. Step 3 ships before step 6, so the history already holds data when the new pages arrive.

New texts follow [ADR-017](ADR-017-language-support.md). Layouts are checked in English and Turkish, at the default size and at 1200×800, in both themes.

## Validation

Checked on 2026-12-24 with the trial build 1.7.0-test.3 (Setup edition) on one desktop PC with Windows 11 and 12 logical processors, and with an own console service beside it.

**Passed**

- [x] LocalService finds the owner of the signed-in user's session, and the SID of the pipe client is read: the user who asks gets the names of their own apps. Setup edition, one user. (A5)
- [x] A standard user can neither open `metrics.db`, `-wal` and `-shm` nor write into the folder, also after an update from test.2 to test.3. The service goes on recording, and the history before the update stays.
- [x] Cost without a window: 0.17 % of one core over 110 s, 12.2 MB of private memory for the whole service. The network trace of LocalService was not part of this measurement.
- [x] Minutes from 10-second samples agree with minutes from 1-second samples. Two services beside each other, 8 minutes: processor within 3 points, graphics card within 0.2 points (highest load 13 %), memory within 1.5 %, network within 9 %, disk within 15 %. The rest comes from the edge of a minute: a 10-second sample belongs to one of the two.
- [x] After the service was ended by force, `metrics.db` was whole and held every finished minute (both services above).

**Open.** These were planned before the release that contains step 3. The maintainer decided on 2026-12-24 to release 1.7.0 first. They are still to be done, and what they find is fixed in a later version.

- [ ] The same names and access rights in the Store edition, and with a second Windows user signed in. (A5)
- [ ] 24 hours without a window under LocalService: no crash, no lost connection.
- [ ] One hour without a window, on a laptop too.
- [ ] Sleep, hibernation, fast startup and a changed clock leave gaps and no false peaks.
- [ ] The last full minute before a forced power-off is in the file.

## Consequences

- PulseService does a little work all the time. Until now it did none without a window.
- Pulse keeps usage data for the first time: which app was in use when. The privacy text, the Store listing and the README have to say so before the release that contains step 3.
- New dependency: the SQLite of Windows. New documents: metric history, time bar. Updated: [05](../05-ipc.md), [10](../10-storage.md), [11](../11-threading.md), [19](../19-windows-apis.md), [24](../24-health-metrics-task-manager.md), [31](../31-ui-design-system.md).
- Screenshots, the guide and many widget tests of the shell change.
- System Health loses the health score and *Customize dashboard*: the tiles they belong to no longer exist.
- ADR-012 and doc 34 have a note that points here.

## Limitations

- Nothing from before the installation, and nothing while the service is stopped.
- One value per minute. A drop of a few seconds shows only in the maximum, or not at all.
- An app that has ended and is not in `ProcessDisplayNames` shows its file name.
- A past app cannot be sorted into *Apps* and *Background*: that depends on its windows, which only a running app has.
- Processor temperature is not shown. Windows has no documented interface for it ([24](../24-health-metrics-task-manager.md)).

## Rejected alternatives

| Alternative | Why not |
|-------------|---------|
| The app records, not the service | Records only while Pulse runs, and not before sign-in |
| Keep the history in memory only | A restart or a blue screen erases exactly the part that matters |
| Windows Performance Monitor logs (Data Collector Sets) | Pulse would have to create and start a configuration in Windows. It only observes |
| Read SRUM, the usage database of Windows | No documented interface to read app usage from it |
| One sample per second, stored | 60 times the rows for a chart that shows minutes |
| Everyone sees every app name | Tells users of a shared PC about each other |
| Off by default | Empty when it is first needed. The notice and the switch keep the choice with the user |
| Mockup A (tabs, dense table) and B (icon rail, heat map) | The maintainer chose the time bar |

## References

- [`SYSTEM_PROCESS_INFORMATION`](https://learn.microsoft.com/windows/win32/api/winternl/nf-winternl-ntquerysysteminformation) (`SessionId`), [`WTSQuerySessionInformation`](https://learn.microsoft.com/windows/win32/api/wtsapi32/nf-wtsapi32-wtsquerysessioninformationw), [Remote Desktop Services permissions](https://learn.microsoft.com/windows/win32/termserv/terminal-services-permissions)
- [`HandlerEx`](https://learn.microsoft.com/windows/win32/api/winsvc/nc-winsvc-lphandler_function_ex): a service hears of a sign-in only if it was loaded before it
- [`ImpersonateNamedPipeClient`](https://learn.microsoft.com/windows/win32/api/namedpipeapi/nf-namedpipeapi-impersonatenamedpipeclient), [LocalService account](https://learn.microsoft.com/windows/win32/services/localservice-account)
- SQLite: [in Windows](https://learn.microsoft.com/windows/apps/develop/data-access/sqlite-data-access), [WAL](https://www.sqlite.org/wal.html), [`synchronous`, `secure_delete`, `max_page_count`](https://www.sqlite.org/pragma.html), [public domain](https://www.sqlite.org/copyright.html)
