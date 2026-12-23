# 47 — Diagnostics

| Field | Value |
|-------|-------|
| Status | In development (branch `feat/time-bar-interface`) |
| Decision | [ADR-018](decisions/ADR-018-time-bar-and-metric-history.md) |
| Code | `lib/features/diagnostics/`, `lib/application/diagnostics_controller.dart`, `lib/presentation/diagnostics/` |

The page answers one question: does Pulse itself work? It says so in a sentence, and shows the way of an event in four steps: Windows, Pulse service, connection, this window. The line ends at the step that does not work.

## Architecture

```text
DiagnosticsController   ServiceLifecycleController   MetricRecordingController
              └───────────────────┬───────────────────┘
                         PulseMeasurements     plain values, no words
                                  ↓
                          PulseCondition       sentence, four steps, limits
                          ┌───────┴───────┐
                  DiagnosticsPage    report "Pulse itself"
```

## Responsibilities

- `PulseMeasurements` holds what was measured. A value that was not measured is null, never zero.
- `PulseCondition` turns it into words and names the first thing that is wrong. The page and the report use the same words.
- `PulseLimits` holds the limits Pulse sets itself: 150 MB, 50 ms for an answer, 60 pictures a second, near zero processor.
- `DiagnosticsController` reads the values every second while the page is open, and measures how long an answer takes.

## Public API

| Name | Use |
|------|-----|
| `PulseCondition(measurements, now:)` | `summary`, `steps`, `limits`, `limitsSentence` |
| `DiagnosticsController.measure(...)` | The values of this moment |

## Example

To add a value: add it to `PulseMeasurements`, then to the `facts` of its step if many people need it, otherwise to its `details`.

## Limitations

- The number of pictures a second is what the window could draw, from the time one picture takes. Pulse draws only when something changes.
- When the service does not answer, the steps before it are shown as unknown.

## Future improvements

- The values of the last minutes, to see when a problem began.
