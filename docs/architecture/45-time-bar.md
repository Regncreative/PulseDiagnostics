# 45 — Time bar: Timeline, System Health and History

**Status:** Implemented, unreleased. Decided in [ADR-018](decisions/ADR-018-time-bar-and-metric-history.md), part B. The recorded values come from [44](44-metric-history.md).

**Question it answers:** "What was going on at that moment?"

---

## Architecture

```
PulseService ── MetricHistory, MinuteApps, TimelineSnapshot (range)
      │
      ├─► MomentController            now, or a picked minute; the 24 hours of the time bar
      │        ├─► MomentBar          strip, previous and next event, Back to now
      │        ├─► Timeline           opens the picked event
      │        └─► System Health      recorded rows and apps instead of live ones
      ├─► TimelineWindowController    the window of the Timeline: 1, 2, 6, 24 hours or dates
      │        └─► HistoryChart + event list
      └─► WeekHistoryController       seven days, every 5 minutes while the page shows
               └─► HistoryPage
```

The controllers live as long as the app. They ask PulseService only while a page that needs them is on screen.

## Responsibilities

| Part | Does |
|------|------|
| `application/moment_controller` | The one state that Timeline and System Health share: the moment, the resource, the open event |
| `application/timeline_window_controller` | Events and values of the window, joined with live events. Knows when events are missing |
| `application/week_history_controller` | Totals and problems of the last seven local days |
| `features/history/metric_history_view` | Recorded values in chart units, gaps and why they are there |
| `features/history/moment_sentence`, `presentation/health/health_sentence` | The sentence for a past moment and for now |
| `features/history/recorded_apps` | Apps of a minute; what is not stored by name becomes *Everything else* |
| `features/history/widgets/history_chart` | The one chart for window, time bar and days |
| `presentation/health/resource_usage` | Colors, units and scale of the five resources, for every page |

## Pages

| Page | Content |
|------|---------|
| Timeline (Ctrl+1) | Sentence, chart of the window, *What Windows reported*, the apps of the moment, time bar. An event opens in place |
| System Health | Five rows, one per resource: value, chart and the app that uses the most; the open row lists more. Now: the last minute, live, with *All apps and services* beside it. A past minute: half an hour before and after it |
| History (Ctrl+8) | Seven days, one row each: a sentence, the chart, the problems. An event or a day opens on the Timeline |

## Rules

- **The sentence** follows fixed rules, the first match wins: off or asleep, a problem within two minutes, not recorded, busy (80 %), working (30 %), quiet. It says *meanwhile*, never *because*.
- **Colors** belong to the resource, never to its load.
- **The maximum** is written on every chart and is the same on every page: 100 %, installed memory, or for disk and network the lowest fixed step above the highest value of the week.
- **A gap stays empty** and says why: off, asleep or off, not recorded, or before the history began. It is never drawn as zero.
- **A past moment** shows recorded values only. What is not recorded (cores, temperatures, disk health) is hidden, not shown as of now.

## Keyboard

With the focus on the time bar: left and right arrows move one minute, Ctrl with an arrow goes to the previous or next problem, Escape goes back to now. Screen readers hear the time and the sentence.

## Older PulseService, or recording off

| Case | What the app does |
|------|-------------------|
| Service without metric history | Timeline: the list in full width without chart and time bar, showing the events loaded so far. System Health: live values. History: says that PulseService must be updated |
| Recording is off | Says so, with a way to the setting. Events still show |
| Just installed or updated | Says since when Pulse records. A notice tells once what is kept, with *Turn off* |

## Public API

`MomentController.pick`, `openEventAt`, `backToNow`, `step`, `selectResource`; `TimelineWindowController.setSpan`, `setCustomRange`, `reload`; `MomentSentence.of`; `HistoryChart`; `historyMaximum`, `historyGaps`.

## Example

`moment.openEventAt(event)` on any page, then opening the Timeline, shows the event opened in its list, the marker at its minute and the apps of that minute. History uses exactly this.

## Tests

`moment_controller_test`, `timeline_window_controller_test`, `moment_bar_test`, `history_chart_test`, `metric_history_view_test`, `week_history_test`, `system_health_page_test`, `top_bar_test`. `layout_overflow_test` checks the pages at 1200×800 and with large text.

## Limitations

- PulseService sends at most 500 events of a range. The Timeline says when older ones are missing and suggests a shorter window.
- The time bar covers 24 hours. Older moments are reached through History or *Dates*.
- An app that has ended and has no entry in `ProcessDisplayNames` shows its file name. Its icon is found only while it runs or if Windows knows its place (`ProgramLocator`).
- The texts are English only until the next parts of [ADR-017](https://github.com/Regncreative/PulseDiagnostics/pull/85).
