# 16 — Build System

## Toolchain

VS 2022 + Windows SDK, CMake 3.25+, Flutter 3.50.4+, protoc, vcpkg (protobuf, sqlite3, gtest).

### Flutter version

- CI and releases use one exact version, set in `.github/workflows/ci.yml` and `release.yml`. `apps/pulse_app/pubspec.yaml` names the oldest version Pulse is tested with, so an older Flutter stops at `flutter pub get`.
- Versions before 3.50.3 can corrupt the accessibility tree ([flutter/flutter#190431](https://github.com/flutter/flutter/issues/190431), [#193372](https://github.com/flutter/flutter/issues/193372)). Built with 3.44.8, the code after 1.6.3 left screen readers with an empty window as soon as Pulse opened (1.6.3 itself did not).
- Material widgets come from the package `material_ui`, because Flutter 3.50 deprecates `package:flutter/material.dart`. In tests, `findTooltip` (`test/support/tooltip_finder.dart`) finds tooltips that `find.byTooltip` misses for this reason.

### Renderer

`windows/runner/main.cpp` turns Impeller off, so Pulse draws with Skia. Impeller has been the default on Windows since Flutter 3.47. Idle on the Timeline, median of five runs on one PC (2026-12-24):

| Build | Working set | Private bytes |
|-------|-------------|---------------|
| 3.44.8, Skia | 149 MB | 176 MB |
| 3.50.4, Skia | 146 MB | 175 MB |
| 3.50.4, Impeller | 161 MB | 211 MB |

The limit is 150 MB (`AGENTS.md`). Measure again with each new Flutter version: Flutter may remove Skia from Windows one day.

## Targets (v1)

| Target | Notes |
|--------|-------|
| `PulseService.exe` | Link `wevtapi`, `advapi32`; **not** `tdh` / `mi` required for v1 |
| `Pulse.exe` | Flutter Windows |
| `pulse_proto` | Generated C++/Dart |
| Unit / integration tests | Google Test + Flutter test |

## Dependencies

vcpkg: protobuf, sqlite3, gtest.

System: Wevtapi for Event Log. Defer TDH/MI until M2/M3.

## Codegen

`tools/codegen/generate_proto.ps1` — same as before.

## Installer

Manual install for v1; WiX later.

## CI

Build + unit/integration with **fixtures** (no live ETW/kernel). Event Log live tests optional/manual.

---

## Related Documents

- [15 — Folder Structure](15-folder-structure.md)
- [18 — Testing](18-testing.md)
