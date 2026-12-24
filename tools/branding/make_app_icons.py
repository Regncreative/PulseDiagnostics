"""Writes every file of the Pulse logo (pulse_logo.py).

  branding/logo/app_icon.svg              vector logo
  branding/logo/app_icon_mono.svg         the same in one color
and under apps/pulse_app/:
  assets/branding/app_icon.svg            vector logo (top bar, empty pages)
  assets/branding/app_icon[_N].png        16-512 px (README, Store package)
  assets/branding/taskbar_icon.png        256 px
  assets/branding/app_icon.ico            tray
  windows/runner/resources/app_icon.ico   Pulse.exe, taskbar, shortcuts

Usage:  python tools/branding/make_app_icons.py
Requires Pillow.
"""

from pathlib import Path

from pulse_logo import render, svg

ROOT = Path(__file__).resolve().parents[2]
MASTERS = ROOT / "branding" / "logo"
APP = ROOT / "apps" / "pulse_app"
BRANDING = APP / "assets" / "branding"
RUNNER_ICO = APP / "windows" / "runner" / "resources" / "app_icon.ico"

PNG_SIZES = (16, 24, 32, 48, 64, 128, 256, 512)

# What Windows asks for at 100-400 % scaling, so that it never has to resize:
# https://learn.microsoft.com/en-us/windows/apps/design/iconography/app-icon-construction
ICO_SIZES = (16, 20, 24, 30, 32, 36, 40, 48, 60, 64, 72, 80, 96, 128, 256)


def write_ico(path):
    largest, *others = (render(px) for px in sorted(ICO_SIZES, reverse=True))
    largest.save(path, format="ICO", sizes=[(px, px) for px in ICO_SIZES], append_images=others)


def main():
    for folder in (MASTERS, BRANDING):
        (folder / "app_icon.svg").write_text(svg(), encoding="utf-8", newline="\n")
    (MASTERS / "app_icon_mono.svg").write_text(svg(mono=True), encoding="utf-8", newline="\n")
    for px in PNG_SIZES:
        render(px).save(BRANDING / f"app_icon_{px}.png", optimize=True)
    render(512).save(BRANDING / "app_icon.png", optimize=True)
    render(256).save(BRANDING / "taskbar_icon.png", optimize=True)
    write_ico(BRANDING / "app_icon.ico")
    write_ico(RUNNER_ICO)
    print(f"Wrote the logo to {MASTERS}, {BRANDING} and {RUNNER_ICO}")


if __name__ == "__main__":
    main()
