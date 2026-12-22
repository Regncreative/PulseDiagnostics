# ADR-016: User-selected Event Log channels

**Status:** **Proposed** (2026-11-02)

**Date:** 2026-11-02

---

## Context

The Timeline reads a fixed set of channels (`collectors/event_log_channels.cpp`): System, Application, Setup, WindowsUpdateClient/Operational, Kernel-PnP/Configuration, Kernel-Power/Thermal-Operational, Kernel-Boot/Operational and Security when readable. Users asked to follow other channels (for example `Microsoft-Windows-TaskScheduler/Operational`), pin the ones they open most and filter the Timeline to one channel.

Constraints:

- AGENTS.md: read-only. Pulse never enables, disables, clears or reconfigures a channel.
- PulseService runs as **LocalService**. Some channels deny it read access; that must be shown, not hidden.
- ADR-007: Event Log stays the only Timeline source. This ADR only widens which channels are read.
- ADR-008: live delivery stays on the per-connection queues; more channels must not stall ingest.

## Decision

1. **Enumeration.** `ListEventLogChannels` returns every channel from `EvtOpenChannelEnum` / `EvtNextChannelPath` whose type (`EvtGetChannelConfigProperty(EvtChannelConfigType)`) is Admin or Operational. For each one it returns:
   - its enabled state (`EvtChannelConfigEnabled`);
   - its record count (`EvtOpenLog` + `EvtGetLogInfo(EvtLogNumberOfLogRecords)`);
   - whether it may be followed: the service must be able to read it, and so must every signed-in user (see 1a). `EvtOpenLog` checks read access for the calling account and fails with `ERROR_ACCESS_DENIED`, exactly like `wevtutil gli`;
   - whether it is built in or tracked.

   Analytic and Debug channels are never listed or tracked. They are high-volume tracing channels, disabled by default. Using them would mean turning them on, and Pulse never makes that configuration change.
1a. **Who may read it.** Any local user can call `SetTrackedChannels`, and live events go to every connected client, so a channel only administrators or a special group may read must not be followed. LocalService passes `EvtOpenLog` on some of those channels, because their access rules grant read to services (`SU`, `LS`). The service therefore also reads the channel's access descriptor (`EvtChannelConfigAccess`, SDDL) and walks its DACL in order, as Windows does. Read (`0x1`) must be granted to Everyone, Authenticated Users, Users or Interactive before any deny for those groups. If not, the channel is reported as access denied. The check is conservative: read granted only through generic rights, a deny entry it cannot parse, or a malformed descriptor all count as denied. On the Windows 11 test PC, 53 of 510 Admin/Operational channels fail it, 21 of them readable by services; all built-in channels pass.
2. **Tracked list.** The service owns it and persists it in `%ProgramData%\Pulse\tracked_channels.json` (`{"version":1,"channels":[...]}`). The file is written to a temp file and then renamed. LocalService has full control of `%ProgramData%\Pulse`.
3. **Updating it.** `SetTrackedChannels` carries the **full** list and is idempotent. The service validates each entry, then diffs it against the running subscriptions: it starts subscriptions for added channels and stops them for removed ones, without a restart. The reply gives each requested channel's status:
   - accepted: tracked, or disabled (no events until the user enables the channel);
   - rejected: access denied, not found, unsupported type, over limit;
   - already built in.

   Only accepted channels are persisted.
4. **Cap.** At most **16** tracked channels (`kMaxTrackedChannels`) on top of the built-in set. Before validating anything, the service rejects a `SetTrackedChannels` request with more than 64 names or a name longer than 256 characters (`CheckTrackedChannelRequest`), so a large request cannot keep it busy probing channels under its lock. An idle subscription costs almost nothing. The cost comes from busy channels: each event is rendered and its message formatted. The snapshot budget is also shared by every channel.
5. **Snapshot.** The Timeline snapshot reads the built-in channels plus the tracked ones, with the existing fair per-channel share.
5a. **Single-log reads.** A snapshot of one channel (`GetTimelineSnapshot` naming a channel) and an event's details (`GetTimelineEventDetail`) are answered only for built-in and tracked channels (`IsBuiltInOrTrackedChannel`, case-insensitive). Any other name is refused with error code 2 before the log is opened. Otherwise any local user could ask the service for a log that 1a never checked, such as one only services may read. Removing a channel from the list also ends access to its events' details. The Timeline reloads its snapshot when the list changes, so those events leave it. The names `System`, `*`, `Diagnostics` and an empty one stand for every followed log, as older apps expect. `GetTimelineSnapshot.single_channel` asks for the named log alone, which is the only way to read `System` alone; the same check applies ([05](../05-ipc.md)).
6. **App.** A *Manage channels* screen lists the channels with search, check boxes and visible states. For a disabled channel it shows the command `wevtutil sl <channel> /e:true` for the user to run. Pulse never runs it. Favorites stay app-local (SharedPreferences). The Timeline gets a channel filter: one channel, or all of them merged.
7. **Unknown events.** Events without a catalog rule are titled `<provider> · Event <id>` and keep the first line of the raw message as summary.

## Consequences

- New: `collectors/event_log_channel_catalog`, `collectors/live_channel_subscriptions`, `collectors/tracked_channels_store`, wire messages 41–44, the app's `ChannelsController` and *Manage channels* screen.
- The list is per machine, not per Windows user.
- Protocol version stays 1: messages are additive. An older service answers the new requests with "unknown message", and the app then reports that the service must be updated.

## Limitations and future work

- A channel disabled when it was subscribed is subscribed again when the user next opens *Manage channels* or saves the list. Pulse does not watch channel configuration.
- Listing every channel takes a moment. On the Windows 11 test PC there were 1,231 channels, 505 of them Admin/Operational, listed in about 350 ms. It runs only when *Manage channels* opens.
- Custom views, per-channel retention and channel-specific explanations are out of scope.

## References

- [EvtOpenChannelEnum](https://learn.microsoft.com/windows/win32/api/winevt/nf-winevt-evtopenchannelenum), [EvtNextChannelPath](https://learn.microsoft.com/windows/win32/api/winevt/nf-winevt-evtnextchannelpath)
- [EvtGetChannelConfigProperty](https://learn.microsoft.com/windows/win32/api/winevt/nf-winevt-evtgetchannelconfigproperty), [EVT_CHANNEL_TYPE](https://learn.microsoft.com/windows/win32/api/winevt/ne-winevt-evt_channel_type)
- [EvtGetLogInfo](https://learn.microsoft.com/windows/win32/api/winevt/nf-winevt-evtgetloginfo)
- [Channel `access` attribute](https://learn.microsoft.com/windows/win32/wes/eventmanifestschema-channeltype-complextype) (SDDL; the sample labels `0x1` read, `0x2` write, `0x5` read and clear), [How DACLs control access to an object](https://learn.microsoft.com/windows/win32/secauthz/how-dacls-control-access-to-an-object), [Null DACLs and empty DACLs](https://learn.microsoft.com/windows/win32/secauthz/null-dacls-and-empty-dacls)
- [ADR-007](ADR-007-event-log-only-v1.md), [ADR-008](ADR-008-hot-cold-live-queues.md)
