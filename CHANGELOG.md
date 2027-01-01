# Changelog

All notable changes to Pulse are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- **Open dump file** on the Crashes page explains the dump files (`.dmp`) of blue screens: the stop code, the drivers at work and, when the file has it, the speed of the memory. Several files are compared, so that a driver or a memory profile (XMP or EXPO) behind them stands out. Pulse calls it a clue, not proof. The files are read on this PC only and not changed ([ADR-019](docs/architecture/decisions/ADR-019-dump-files.md)).
- **Pulse in French**: every page, the notifications, the explanations of events and crashes, the reports and Setup. Pulse starts in French on a French Windows, and *Settings > Look > App language* offers *Français* ([#108](https://github.com/Regncreative/PulseDiagnostics/issues/108)).
- The Crashes page names the .NET exception that ended an app, and says what it means when a file was missing, access was denied or the memory ran out. Different exceptions of one app are now separate causes.

### Changed

- Pulse needs about 11 MB less memory after the start: a page is built when it is opened for the first time.
- The Assistant's settings and messages now say that the port and key of LM Studio also work for another OpenAI-compatible server on this PC, such as llama.cpp. They called every such server LM Studio.

### Fixed

- Notifications about a busy processor or full memory depended on the System Health page to ask for readings again after PulseService was restarted. They no longer do.
- Pulse showed more processor use than Task Manager, a third more on the PC where it was measured, and could warn about a busy processor too early. It now shows the share of time the processor was busy, as Task Manager does since the Windows 11 updates of 2025. Values already recorded in History stay as they are.
- System Health listed one logical processor too many, the average of all, and sorted them 0, 1, 10, 11, 2.

## [1.7.0] — 2026-12-24

### Added

- **History**: PulseService records once a minute how busy the PC is and which apps use the most, and keeps the last seven days on this PC. No window titles, files or websites are recorded. Settings → Privacy and history turns it off, shows its size and deletes it, and Pulse tells about it once after the update. Uninstalling deletes it too. Other Windows users of the PC see the sum of your apps, not their names.
- The **Timeline** shows the events next to what the PC was doing: a chart of processor, memory, disk, network and graphics card, and the apps that used the most at that moment. The time bar at the bottom covers the last 24 hours. A click on it, on the chart or on an event shows that moment, with the time the PC was asleep or off marked.
- **System Health** shows a picked moment of the last 24 hours as five charts around it, half an hour before and after, with the apps that used the most.
- **History** page (Ctrl+8): the last seven days, one row each, with a sentence, the day's chart and its problems. An event or a whole day opens on the Timeline.
- **Pulse in Turkish**: Pulse now starts in the language of Windows when that is Turkish, and in English otherwise. *Settings > Look > App language* offers *Same as Windows*, *English* and *Türkçe* and applies at once. Every page is translated, and so are notifications, the menu beside the clock, error messages, the explanations of events and crashes, and the PDF files and web pages of Reports. What Windows itself writes stays in its own language. CSV and JSON files, which are for programs, stay English.
- **Setup** speaks Turkish on a Turkish Windows, and the *Uninstall* shortcut in the Start menu is named in the same language. The Store lists Turkish as a language of Pulse, and the README can be read in Turkish.
- The Assistant offers its questions in the app's language and is told to answer in the language you ask in. How well it does depends on the model you chose.
- The Timeline's search finds an event by its explanation in the language on screen and in English, and treats *I*, *İ*, *ı* and *i* as the same letter.
- System Health and the Inventory write numbers, units and the names of Windows' own programs as Windows does in Turkish: *%82,5*, *50 MB/sn*, *Hizmet Ana Bilgisayarı*.

### Changed

- **New logo**: nine squares, brighter where more happened. It keeps its lime green when you pick another accent color.
- The pages stand by name in one row at the top of the window, with search, theme and settings beside them. They were icons at the left edge, and an icon alone does not tell what a page is. Names that do not fit, for example with large text, move into a *More* menu. The shortcuts stay the same.
- System Health starts with a sentence that says what the PC is doing and which app is behind it. Below it, one row each for processor, memory, disk, network and graphics card shows its value, its last minute and the app that uses the most. The busiest one is open and lists more apps, a click opens another, and an app leads to its processes. A picked moment looks the same, so now and then can be compared. *All apps and services* lists everything that runs with its use of all five, sorted by any of them. Values of apps are averages over five seconds, so the lists stay readable.
- Charts keep one color per resource and a fixed scale with its maximum written beside it. They changed color with the load, and some stretched small values over the whole height.
- The Timeline shows the events of the last two hours at first, with 1, 6 and 24 hours and any dates to choose from. PulseService reads the events of that time from the Windows logs, so older ones no longer need to be loaded first.
- Pages use the whole width of a large window. They stopped at 1600 pixels and left empty stripes at both sides.
- An event opens in place, below its line, instead of in a panel beside the list.
- **Crashes** shows each cause as a line with a mark for every time it happened. A click opens it in place: what happened, what helps, and the way to that moment. The counters and the panel at the side are gone.
- **Inventory** starts with the whole PC on one page, one line for each part, and says whether every device works. A line opens its list with filters, sorting and details that open in place. The search covers everything at once.
- **Reports** shows the file before it is saved: the first page of the PDF, the web page, or the lines of the CSV or JSON file. PDF and web page are new: they start with a sentence that says what matters, then list what it is made of in plain words. The folder can be changed on the page and opened after saving.
- **Diagnostics** shows whether Pulse works in one sentence, and the way of an event from Windows to the window in four steps with the number that says most about each. The line ends at the step that does not work. Every other value opens below its step, and the bottom shows how much of its own limits Pulse uses.
- **Assistant** makes your question the headline and shows beside the answer what Pulse read for it, so you can check it. It offers questions that follow from the answer, earlier questions stay one click away, and the first steps say what is still missing for an AI on this PC.
- **Settings** has seven parts instead of ten, and each starts with a sentence that says what is set now. *Look* shows every change at once on a small example. *Privacy and history* lists everything Pulse keeps on this PC and for how long, on one line of days, with the way to delete each. *Reset the look* puts back only how Pulse looks.
- *Closer rows* in Settings brings the rows of the Timeline, the lists of apps and Inventory closer together. As *Compact mode* it only made the text smaller.
- The export folder is chosen in the folder window of Windows instead of typed, and settings can be loaded from any file. A file that is not from Pulse is refused; it used to say *Done*.
- *Reset all settings* takes effect everywhere at once. Hidden events stayed hidden until the next start.

### Removed

- The health score and *Customize dashboard* in System Health. The page no longer consists of tiles that could be hidden or moved.
- *Performance mode* in Settings. *Performance* changed nothing, and *Battery* only turned animations off, which *Movement* does.

### Fixed

- Screen readers such as Narrator get the headline of a page as a heading of its own. It was one long text together with the logo and the state of PulseService.
- Screen readers get buttons such as *Copy* in the Inventory and *Save* in Settings, and the headings in the details of System Health, only as large as they are. They spread over what is beside or below them, so that a button contained a whole row or list.
- In the lists of apps in System Health, screen readers get an app and the arrow that shows its processes as two buttons side by side, and the arrow says whose processes it shows. It was a button inside the app's button and only said *Expand* or *Show its processes*. Names in these lists and in the headings of the details are no longer read twice.
- Services that Windows protects, and processes without a file such as System, have an icon in the lists of apps. They showed a letter in a box.
- Refresh in the Timeline's row for missing events works for logs with very long texts, such as *Windows PowerShell*. PulseService can send 2 MB at once. When 500 events were larger than that, it sent nothing, and the Timeline waited up to 90 seconds and then showed an error. It now sends the newest events that fit, and the row stays for the rest.
- Pulse no longer waits for an answer that PulseService cannot send. It gets an error at once.
- The Diagnostics page costs PulseService less: about 1 % of one processor core while it is open, down from 5 %. Every two seconds it asked for all facts about graphics card, memory and disks, only to name the version of Windows.
- Diagnostics no longer says for a moment that PulseService does not answer when you open it for the first time. It showed an error from before Pulse was connected.
- PDF reports show letters such as ş, ğ and ı, and long lists no longer fail: a table over 20 pages could not be saved.
- PulseService deletes its own log files in `%ProgramData%\Pulse\logs` when they are older than 14 days. It kept every one of them before, while the app already deleted its own.
- Wireless events say what happened. Pulse had the two the wrong way round: it called a connection to a wireless network a disconnection, and a disconnection a connection (WLAN-AutoConfig 8001 and 8003).
- Schannel event 36874 says that a client and this PC share no cipher suite. Pulse said that credentials could not be created, which is a different event.
- Ntfs event 7 says that NTFS found an incomplete write. Pulse reported a bad cluster.
- Time-Service event 158 says that one time provider stopped, which is normal for the Hyper-V provider on a PC that is not a virtual machine. Pulse said that time synchronization had stopped, while Windows went on synchronizing the time.
- Diagnostics-Performance event 100 says that Windows recorded how long it took to start. Pulse always called the start degraded, also when the event itself says that it was not.
- Event 7 of Windows Disk Diagnostics says that the diagnostics could not be turned off. Pulse reported a bad block on a disk.
- Pulse explains the event that the audit log was cleared (1102). The rule looked for another provider than the one that writes the event, so it never applied.
- A long message of an event Pulse cannot explain yet is no longer cut inside a letter. A letter such as "ş" at the cut showed as a replacement character.

## [1.6.3] — 2026-12-23

### Changed

- *Mask personal details in exports* no longer says that masked files are safe to share. Windows writes names into the text of messages, where Pulse cannot always tell them from other words, so the setting now asks to look through a file first.

### Fixed

- Notifications for critical Windows events arrive on every page and from the tray. Pulse received new events only while the Timeline was the open page, so with any other page open, or after closing the window to the tray from one, critical events raised no notification.
- Events that Windows logged while another page was open now show when the Timeline is opened again. Live monitoring rests on other pages, and coming back only started it again, so those events never appeared until Refresh. The Timeline now loads them on return, while its events stay on screen, in the same place, with the same event selected. If Windows logged more than Pulse could load, a row in the list marks when events may be missing, and its Refresh loads them.
- Events that Windows logged while the Timeline was loading its first events now show. When Pulse started or reconnected to PulseService, it read the existing events first and started live monitoring after that, so events logged in between never appeared until Refresh. Refresh itself could drop events that arrived while it was loading.
- Refresh in the Timeline's row for missing events now closes a gap in the System log too. PulseService answered a request for System with a share of every log, so Refresh read the same few System events again and the row stayed. It can now read System alone, up to 500 events. With an older PulseService the row stays.
- Lists from PulseService arrive faster, above all long ones such as the events the Timeline loads. Pulse read a reply 4 KB at a time with a pause after each part, so 500 events took more than a second.
- Pulse connects again after PulseService stopped in the middle of a reply. The first part of that reply stayed in memory and was joined with what the restarted service sent, so Pulse did not recognize its greeting.
- Timeline, diagnostics and log exports go to the export directory chosen in Settings. They were always written to Downloads.
- While an event log file (.evtx) is open, Export writes the events of that file, or the one selected in it. It wrote this PC's events instead. Changing a filter also no longer clears the selected event when the filter still shows it.
- *Mask personal details in exports* also hides the account names in the exported events: accounts of other PCs in an opened event log file, and other accounts of this PC. Only the user running Pulse was hidden, so names such as `OTHERPC\alice` stayed readable in Timeline exports, reports and diagnostics.
- *Mask personal details in exports* also hides computers that only a field of an event names, such as the PC a sign-in came from, and the accounts that services run under in the Services report. Built-in accounts such as LocalSystem stay readable.
- An event no longer shows the name of a process that did not write it. Pulse looked up the process ID of an event among the processes running now, but Windows gives the ID of an ended process to a new one. Older events and the events of an opened .evtx file from another PC could therefore name the wrong process. Pulse now shows a name only when that process already ran at the time of the event, and none for .evtx files.
- The details of a process show its path, publisher, user, privileges, architecture and command line. They were empty for nearly every program the user had started: PulseService runs as LocalService, and Windows does not let that account open the programs of a signed-in user. Pulse now reads them itself, without administrator rights, and the Assistant gets them too. For a process that Windows protects, the details say so.
- A process no longer names an unrelated program as its parent. When the parent had ended and Windows had given its ID to a new process, Pulse showed the name of that new process.

## [1.6.2] — 2026-12-20

### Added

- Follow more Event Logs: *Manage event logs* lists every Admin and Operational log on the PC, with its state and record count. Up to 16 can be followed on top of the built-in ones, without restarting the service. Logs can be pinned as favorites, and the Timeline can be filtered to one log. Pulse follows only logs that every user on the PC may read. For a log that is turned off it shows the `wevtutil` command to turn it on, and never runs it. Contributed by Xlanders ([#61](https://github.com/Regncreative/PulseDiagnostics/issues/61), [#62](https://github.com/Regncreative/PulseDiagnostics/pull/62))
- Events Pulse cannot explain yet are titled with their provider and Event ID, instead of a generic title
- System Health's GPU process list explains why its memory values can add up to more than the GPU uses: as in Task Manager, memory that processes share is counted in each of them

### Changed

- The release workflow signs Pulse.exe, PulseService.exe and Setup.exe through SignPath Foundation. Releases stay unsigned until the release certificate is issued
- Pulse.exe's file version information shows the release version (1.6.2) without the internal build number (1.6.1 showed 1.6.1+26), as PulseService.exe does

### Fixed

- The Start menu showed Pulse Diagnostics twice: the shortcut from Setup, and one the app created for notifications every time it started. Setup's shortcut now carries the app id Windows needs for notifications, and the app removes its own copy. The zip build still creates its shortcut, since it has no other ([#60](https://github.com/Regncreative/PulseDiagnostics/issues/60))
- PulseService kept its live Event Log subscriptions open after Pulse was closed, reading and translating every new event for no one. They now close a minute after no window shows the live timeline, and reopen when one does
- Closing the live subscriptions could hang PulseService if an event arrived at the same moment
- Event details and single-log snapshots failed for a log whose name has non-ASCII characters
- Pulse no longer uses a quarter of a processor core while idle. A loading spinner on the Crashes page, hidden until that page is opened, made the app draw 65 frames a second. Pages that are not on screen no longer animate.
- Assistive tools such as screen readers could not press many controls. The page buttons in the navigation rail and the System Health cards did nothing when pressed that way, and Windows saw events, filters, tabs and several buttons as plain text. They are now buttons with an action. A control with a focus ring is now one Tab stop instead of two.
- The Timeline shows its events as soon as they arrive. It kept the loading placeholder until live monitoring had started, which took 6.5 seconds once on the first start after an install. Live monitoring also stops again when the page is left while it is still starting.

### Security

- Any user on the PC could ask PulseService for one log's events or for one event's details from any log the service could open, including logs only services may read. It now answers only for the built-in logs and the ones added in *Manage event logs*

## [1.6.1] — 2026-10-27

### Changed

- Pulse is now called Pulse Diagnostics, the name it already had in the Microsoft Store: window and title bar, tray menu, Start menu and desktop shortcuts, Programs and Features, the service in services.msc (Pulse Diagnostics Service), report headers and the download files (`PulseDiagnostics-Setup-<version>-windows-x64.exe`). Setup upgrades an existing install in place: same folder, settings and history, and it removes the old "Pulse" shortcuts
- The GitHub repository is now [Regncreative/PulseDiagnostics](https://github.com/Regncreative/PulseDiagnostics); links to the old address redirect. Update checks and release links use the new address
- PulseService.exe has file version information (product name and version in Properties → Details), like Pulse.exe

### Fixed

- On PCs with an integrated and a dedicated GPU, System Health showed the integrated one. It now shows the GPU Windows ranks highest for performance, the one apps get when they ask for "high performance"; every GPU stays listed under All GPUs ([#54](https://github.com/Regncreative/PulseDiagnostics/issues/54))
- A GPU with nothing running on it showed "—" instead of 0 %, as Task Manager shows it
- PulseService did not start on Windows Server without the Wireless LAN Service feature: Setup showed "wlanapi.dll was not found" and Pulse stayed offline. Wi-Fi details are now read only when Windows has them ([#50](https://github.com/Regncreative/PulseDiagnostics/issues/50))

## [1.6.0] — 2026-10-24

### Added

- Crashes page (Ctrl+2): blue screens, app crashes and hangs, unexpected restarts, graphics driver resets, service crashes and hardware errors of the last 7, 30 or 90 days, grouped by cause, with a bar per day. Each group says what happened in plain language, how often, which file an app crashed in and who made it, the versions it happened on, and opens the Windows events themselves
- Crash history report (JSON, CSV, HTML, PDF) and a read-only `crash_history` tool for the Assistant

### Changed

- App crashes in the Timeline name the app, the error and the file: "Discord closed unexpectedly after a memory access error. The error happened in nvwgf2umx.dll, part of a device driver." App hangs and service crashes name the app or service
- Ctrl+1–7 follow the sidebar from the top: Crashes is Ctrl+2, so Health moves to Ctrl+3 and Settings to Ctrl+7

### Fixed

- Blue screens, sudden restarts and wake-ups loaded with the Timeline at startup showed the generic wording; only events that arrived later got the detailed explanation

## [1.5.0] — 2026-10-20

### Added

- System Health lists every GPU (for example integrated + dedicated) with its load and memory; the Assistant and health reports include them (#9)
- Timeline: "Hide events like this" hides an event type (provider + Event ID) from the list and its counts; a "hidden events" counter shows them on demand and Settings → Timeline → Hidden events brings them back. Reports and exports are unchanged (#25)
- Starting Pulse while it runs brings the running window forward instead of opening a second one

### Changed

- GPU load is computed like Task Manager: each engine summed over its processes, the GPU showing its busiest engine. Pulse used the busiest single process, which read low when several shared an engine (#9)
- A critical event of a hidden type raises no desktop notification (#25)

## [1.4.3] — 2026-10-18

### Added

- Timeline date filter: *Custom…* picks a from / to date and time; kept in saved searches (#15)
- Assistant replies render Markdown: bold, italic, inline code, headings, lists and code blocks (links are not clickable)

### Fixed

- Pulse could crash in flutter_windows.dll when it closed (#32)
- Resizable BAR showed "Not supported" although Windows offers no way to read it; it now shows *Unknown* (#31)
- Assistant: Enter now sends the message; Shift+Enter adds a line
- Uninstalling left a running Pulse in the tray and its files behind; the uninstaller now closes it first
- Task Manager listed Pulse as "Windows Diagnostics"; it now shows *Pulse*
- Disk health: "Power-On Hours" is now labelled *Power-on time*, matching its days-and-hours value

## [1.4.2] — 2026-10-18

### Fixed

- Disk panel header and overview showed only the system drive's capacity; they now total every local drive (#29)
- Disk identity (interface, model, serial, firmware, partition style, sector size, TRIM) was blank because the disk was opened with read access; it is now read without it (#29)
- Disk identity now describes the disk holding Windows instead of PhysicalDrive0, titled *System disk* (#29)
- Logs showed localized text as mojibake in Notepad and PowerShell 5; new service and app log files start with a UTF-8 byte order mark (#29)

## [1.4.1] — 2026-10-18

### Added

- **Health for every disk** in System Health → Storage → SMART: model, bus, health and temperature for each disk; for NVMe drives also wear, spare capacity, power-on hours, unsafe shutdowns, media errors and data read / written. NVMe critical warnings are spelled out (#12, #20)
- **What woke the PC**: the wake event names the device ("PC Woke Up: Intel(R) Ethernet Connection") or the scheduled task behind a wake timer, with how to stop it
- **Secure Boot update events explained** (TPM-WMI): applied updates are marked as routine, and errors such as the SBAT update failure (1796) say that Windows retries at the next restart. Follows Microsoft's Secure Boot DB and DBX update events article (#25)
- **Deeper Assistant diagnostics** (#17): process details include command line, elevation, architecture, start time and total CPU time; processes can be ranked by private bytes; new read-only `windows_services` tool (for example "is Windows Search running?")
- **Assistant ports and LM Studio API key** (Settings → Privacy → Assistant): change the Ollama or LM Studio port on this PC; the optional key is kept in Windows Credential Manager, never in settings, logs or exports (#21)
- "Local AI not found" now lists what Pulse checked, e.g. *LM Studio server is not running on 127.0.0.1:1234. Start it in LM Studio → Developer.*

### Fixed

- Disk temperature and SMART data were missing: the service opened disks with read access, which the LocalService account does not have. Disk health is now read without it and refreshed every 5 minutes
- Assistant replies from Ollama repeated themselves ("HelloHello!Hello! I…"); LM Studio could drop text split across network packets
- The Assistant kept showing "Connected" after Ollama or LM Studio was closed; a failed send now re-checks the runtime

### Security

- The Assistant connects only to `127.0.0.1` / `::1`: `localhost` is refused, redirects are never followed and proxies are ignored. There is no option to reach another computer or a cloud service

## [1.4.0] — 2026-10-14

### Added

- **Blue screen and sudden restart explanations** from the event data: Kernel-Power 41 tells a blue screen (with stop code name), a forced power-off and a power loss apart; bug check 1001 shows the stop code, usual cause and dump path (works on any Windows language); WHEA-Logger fatal vs corrected hardware errors. Timeline groups Kernel-Power 41 with its bug check as one incident
- **Open an .evtx from another PC** on the Timeline (`PulseService.exe --read-evtx`, run as the user; works while the service is offline) ([ADR-014](docs/architecture/decisions/ADR-014-open-exported-evtx.md))
- **Mask personal details in exports** (Settings → Privacy, on by default): user and computer names, profile paths, account SIDs, e-mail, IP and MAC addresses, serial numbers
- **Update notice** for the GitHub edition (Settings → Updates): manual check plus an optional weekly check, off by default; never downloads anything
- Release workflow in GitHub Actions (draft release with SHA-256 checksums)

### Changed

- Product version stamped **1.4.0** across UI, PulseService, installer and MSIX
- Exports go to **Downloads\Pulse** by default (Documents is blocked for unsigned apps by Controlled folder access)
- Default notification repeat interval 15 → 60 minutes; one toast per alert kind on screen
- README: privacy first, comparison with Event Viewer / Reliability Monitor, how Pulse is built; new security guide
- Packaging finds Visual Studio and the MSVC runtime with vswhere

### Fixed

- Timeline order: days-old events could appear above recent ones (unstable sort past 32 events)
- Exports failed with `PathNotFoundException` under Controlled folder access
- Store edition notifications showed a raw package id instead of the app name
- A stuck start-up step could skip the start-with-Windows setup on the first launch after Setup

## [1.3.0] — 2026-10-13

### Removed

- **AI Integration (PulseMCP)** — the MCP bridge for Claude Desktop, Cursor, VS Code, Windsurf and Cline, its private Node runtime (~100 MB), Settings → AI Integration and Diagnose → MCP ([ADR-013](docs/architecture/decisions/ADR-013-remove-pulsemcp.md)). The local Assistant (Ollama / LM Studio) stays. On first launch Pulse removes the client entries it had added (backed up first); Setup deletes the old files

### Changed

- Product version stamped **1.3.0** across UI, PulseService, installer and MSIX
- Lime Midnight app icon for Pulse.exe, taskbar, tray and Store tile
- Midnight-styled installer: dark wizard, lime Pulse mark
- The app log is written to `%LOCALAPPDATA%\Pulse\logs\app\` (JSON lines, 14 days) and records uncaught errors
- Assistant status tool renamed `mcp_self` → `pulse_status`
- The UAC prompt for Start / Stop / Restart service opens in front of Pulse; a cancelled prompt and a blocked request (error 5) now show different messages
- Inventory state traces moved to debug logging
- LICENSE is detected as MIT on GitHub; README documents the code signing policy

### Fixed

- Pulse.exe could crash (`flutter_windows.dll`, 0xc0000005) after **Start / Stop / Restart service**: the UAC launch and wait ran on the UI thread
- PulseService connections leaked until the service logged "pipe slots exhausted" and Diagnose → Connected clients kept climbing (PulseMCP handshake failures; Restart IPC Connection)
- "Latest" badge went to a pinned event instead of the newest one
- Setup left ~41 MB behind on upgrade (`PulseService.pdb`, `redist\VC_redist.x64.exe`) and an empty `redist` folder; the taskbar icon could stay blank after an icon change
- Packaging could hang on a leftover smoke-test process

## [1.2.0] — 2026-10-12

### Changed

- Product version stamped **1.2.0** across UI, PulseService, installer, MSIX and PulseMCP
- **Midnight visual identity** ([ADR-012](docs/architecture/decisions/ADR-012-midnight-visual-identity.md)): near-black canvas, flat panels, lime signature accent, bundled Geist and Geist Mono fonts
- Icon rail replaces the sidebar; command search moves into the title bar
- Timeline: plain-language hero for the last hour, 24-hour activity strip, story-feed rows, and an Explained / Technical / Raw XML inspector
- System Health: Overview bento with system pulse, memory ring, CPU, GPU and network tiles
- Reports, Assistant, segmented controls and form fields restyled for Midnight

### Fixed

- System Health showed "Windows 10" on Windows 11 because the registry ProductName was never updated by Windows
- Assistant send icon was white on the accent fill and hard to read
- PulseService registered an unquoted image path (`C:\Program Files\…`), the classic unquoted service path issue; the path is now quoted and Diagnose no longer reports a path mismatch
- Diagnose showed build version 1.1.0 for the 1.2.0 service
- Microsoft Store package now embeds the full PulseMCP payload (launcher, private Node runtime and server); earlier Store builds could miss the server files

### Upgrade notes

- The accent preference is re-keyed: every install starts on the new lime accent once; pick another under Settings → Appearance
- Install over 1.1.0 using `Pulse-Setup-1.2.0-windows-x64.exe`
- See [docs/releases/v1.2.0.md](docs/releases/v1.2.0.md) and [docs/guides/upgrade-notes.md](docs/guides/upgrade-notes.md)

## [1.1.0] — 2026-08-13

### Added

- **Local AI Assistant** — Ollama / LM Studio chat with read-only diagnostic tools (no cloud AI, no system modification)
- Background mode with system tray, monitoring, and local Windows notifications for critical conditions
- System Health semantic utilization colors (green 0–49%, yellow 50–69%, orange 70–89%, red 90–100%)
- Assistant sidebar navigation, manual model selection, streaming replies, and session-only history
- Microsoft Store MSIX packaging with packaged `PulseService` (`desktop6:Service` / `packagedServices`)

### Changed

- Product version stamped **1.1.0** across UI, PulseService, installer, and PulseMCP
- Improved switch interaction, navigation, and System Health visualization

### Fixed

- Assistant composer clears after a successful send
- Persisted Local AI model can be changed from the chat header

### Upgrade notes

- Install over 1.0.0 using `Pulse-Setup-1.1.0-windows-x64.exe`
- Confirm Diagnostics → App / Service show **1.1.0**
- If you use MCP: **Settings → AI Integration → Unregister → Register**
- See [docs/releases/v1.1.0.md](docs/releases/v1.1.0.md) and [docs/guides/upgrade-notes.md](docs/guides/upgrade-notes.md)

## [1.0.0] — 2026-08-03

### Added

- First **stable** public release of Pulse for Windows 10/11
- Timeline with human-readable Event Log events, live monitoring, search, filters, and date presets
- System Health (CPU, memory, GPU, disk, network) with live charts
- Inventory (system, devices, software) via read-only Windows APIs
- Reports export (JSON, CSV, HTML, PDF)
- Diagnostics for PulseService, IPC, collectors, and PulseMCP
- Settings including optional **AI Integration** (PulseMCP) for Cursor and Claude Desktop
- Inno Setup installer that registers and starts PulseService

### Changed

- Product version stamped **1.0.0** (no beta channel label in UI or binaries)
- PulseMCP aligned to **1.0.0** with the product line
- Documentation and packaging updated from beta wording to stable release

### Security

- Observation-only: no injection, hooks, or OS modification
- Local-first: no telemetry, cloud, or accounts
- Elevation only for explicit service install / repair actions

### Upgrade notes

- Install over a previous beta using `Pulse-Setup-1.0.0-windows-x64.exe`
- Re-register AI clients after upgrade: **Settings → AI Integration → Unregister → Register**
- See [docs/releases/v1.0.0.md](docs/releases/v1.0.0.md) and [docs/guides/upgrade-notes.md](docs/guides/upgrade-notes.md)

## Prior pre-releases

Beta trains (`0.1.x-beta` … `0.3.2-beta`) are documented under [docs/releases/](docs/releases/).
