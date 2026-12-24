# Pulse Brand Identity

**Product:** Pulse  
**Company:** Regn Creative  
**Document version:** 2.0  
**Date:** 2026-12-24

---

## Logo

**Name:** Busy moments

Nine squares, three by three. Each stands for a moment, and it is brighter the more happened in it. This is what Pulse shows: when the PC was busy, and when it was quiet.

The bright squares rise like the peak of the logo before it (*Telemetry Peak*, until 1.6).

It avoids medical hearts, ECG lines, shields, bugs and magnifying glasses.

### Concepts considered

| Concept | Verdict |
|---|---|
| One dark sign on a lime tile: flowing or angular P, bars, hill, ring, thicker peak | Too close to the logo before it |
| Ring with a dot, rings, folded P, cat | Less about what Pulse shows |
| The grid without quiet squares, as a P, as a glow or as dots | The first version says *some moments are quiet* |
| **Busy moments** | Chosen by the maintainer |

---

## Geometry

Design grid: **28 × 28** units.

- Squares of 8 units, corner radius 2.4, gaps of 2
- No tile and no margin: the squares reach the edge of the picture

| | Left | Middle | Right |
|---|---|---|---|
| **Top** | quiet | busy | quiet |
| **Middle** | quiet | busy | some |
| **Bottom** | some | busy | little |

---

## Color palette

| Shade | Hex |
|---|---|
| Busy | `#C8F04A`, the default accent of the app |
| Some activity | `#8CCB2B` |
| Little activity | `#3F6B1C` |
| Quiet | `#303238` |

The colors are fixed. The accent a user picks in Settings changes the app, not the logo, so the logo in the window is the one on the taskbar. The one-color version tells the shades apart by opacity: 100, 65, 35 and 15 %.

---

## Sizes

Pictures are drawn for each size with edges on whole pixels, not scaled down from a large one. Below 20 px the quiet squares are left out, because they only blur the picture there.

`app_icon.ico` holds every size Windows uses between 100 and 400 % scaling ([Construct your Windows app's icon](https://learn.microsoft.com/en-us/windows/apps/design/iconography/app-icon-construction)): 16, 20, 24, 30, 32, 36, 40, 48, 60, 64, 72, 80, 96 and 256 px, and 128 px. The Store package is the exception: its packaging tool scales `app_icon_512.png` itself.

In the app the logo is an SVG. It is sharp at 28 px and its multiples.

---

## Files

`tools/branding/pulse_logo.py` is the one place that knows the shape and the colors. Everything else is generated.

| Path | Purpose |
|---|---|
| `branding/logo/app_icon.svg` | Vector logo |
| `branding/logo/app_icon_mono.svg` | Vector logo in one color |
| `apps/pulse_app/assets/branding/*` | Top bar, tray, README and Store package |
| `apps/pulse_app/windows/runner/resources/app_icon.ico` | `Pulse.exe`, taskbar and shortcuts |
| `tools/installer/branding/*` | Pictures of Setup |

After a change of `pulse_logo.py`:

```bash
python tools/branding/make_app_icons.py
python tools/installer/make_wizard_images.py
```

---

## Usage

**Do**

- Use `PulseBrandMark` in the app
- Keep clear space of at least one square around the logo
- Prefer dark surfaces

**Don’t**

- Add a tile, gradients, shadows or outlines
- Stretch, rotate or recolor the logo, or change which squares are bright
- Place it on photos

---

## Window identity

| Field | Value |
|---|---|
| Window title | Pulse |
| Product name | Pulse |
| Company | Regn Creative |
| File description | Windows Diagnostics |
| Executable | `Pulse.exe` |
| Copyright | Copyright (C) 2026 Regn Creative. All rights reserved. |

The desktop shell uses a custom title bar blended with Pulse chrome, dark-mode DWM styling, Windows 11 rounded corners, and Mica/Acrylic when the OS supports it.
