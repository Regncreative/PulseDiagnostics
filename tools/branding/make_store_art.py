"""Draws the pictures of the Microsoft Store page: icon, poster, box art and
the wide background picture.

    python tools/branding/make_store_art.py <folder with the Store pictures>

The folder is the one PULSE_STORE_SCREENS named when readme_screenshots.dart
ran (apps/pulse_app/test/screenshots). The pictures go beside them:

  icon-300.png, icon-150.png, icon-71.png   the logo
  background-3840x2160.png                  no text, for every language
  <language>/poster-1440x2160.png
  <language>/box-2160x2160.png

Sizes: https://learn.microsoft.com/en-us/windows/apps/publish/publish-your-app/msix/screenshots-and-images
Needs Pillow and Microsoft Edge, which lays out the pages and saves them.
"""

import random
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image

from pulse_logo import COLORS, render, svg

FONTS = Path(__file__).resolve().parents[2] / "apps/pulse_app/assets/fonts"
EDGE = Path(r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe")
CANVAS = "#08080A"

TEXTS = {
    "en": {
        "slogan": ("See what Windows", "is really doing."),
        "line": "What Windows reported, and what your PC was doing at that moment.",
        "facts": ("Read-only", "Stays on your PC", "No telemetry"),
    },
    "tr": {
        "slogan": ("Windows'un gerçekte", "ne yaptığını görün."),
        "line": "Windows ne bildirdi, o anda bilgisayarınız ne yapıyordu?",
        "facts": ("Yalnızca izler", "Bilgisayarınızda kalır", "Telemetri yok"),
    },
    "fr": {
        "slogan": ("Voyez ce que Windows", "fait vraiment."),
        "line": "Ce que Windows a signalé, et ce que faisait votre PC à ce moment-là.",
        "facts": ("Ne fait qu'observer", "Reste sur votre PC", "Sans télémétrie"),
    },
}

STYLE = f"""
@font-face {{ font-family: Geist; font-weight: 400; src: url('{(FONTS / "Geist-Regular.ttf").as_uri()}'); }}
@font-face {{ font-family: Geist; font-weight: 500; src: url('{(FONTS / "Geist-Medium.ttf").as_uri()}'); }}
@font-face {{ font-family: Geist; font-weight: 600; src: url('{(FONTS / "Geist-SemiBold.ttf").as_uri()}'); }}
* {{ margin: 0; box-sizing: border-box; }}
body {{ background: {CANVAS}; color: #F4F4F5; font-family: Geist; overflow: hidden; }}
main {{ position: relative; overflow: hidden; text-align: center; }}
.name {{ display: flex; align-items: center; justify-content: center; font-weight: 600; }}
.slogan {{ font-weight: 600; letter-spacing: -0.035em; line-height: 1.04; }}
.slogan b {{ color: {COLORS["A"]}; font-weight: 600; }}
.line {{ color: #A6A6AD; }}
.facts {{ display: flex; justify-content: center; }}
.facts span {{ border: 2px solid #2C2C31; border-radius: 99px; color: #D6D6DA; display: flex; align-items: center; font-weight: 500; }}
.facts i {{ background: {COLORS["A"]}; border-radius: 26%; }}
.shot {{ position: absolute; border: 2px solid #2C2C31; border-radius: 28px; box-shadow: 0 0 220px 10px #C8F04A24; }}
"""


def _page(language: str, width: int, height: int, screens: Path) -> str:
    """Poster (2:3) or box art (1:1): name, slogan and the Timeline below."""
    texts = TEXTS[language]
    tall = height > width
    u = width / 1440  # one pixel of the poster
    slogan = 128 if tall else 104
    top, shot = (150, 950) if tall else (100, 660)
    facts = "".join(f"<span style='gap:{14*u}px;padding:{15*u}px {26*u}px'><i style='width:{15*u}px;height:{15*u}px'></i>{fact}</span>" for fact in texts["facts"])
    picture = (screens / language / "1-timeline.png").as_uri()
    # The poster cuts the picture off right of the moment of the crash.
    return f"""<!doctype html><meta charset=utf-8><style>{STYLE}</style>
<main style='width:{width}px;height:{height}px;padding-top:{top*u}px'>
<div class=name style='gap:{26*u}px;font-size:{54*u}px'><div style='width:{84*u}px;height:{84*u}px'>{svg()}</div>Pulse Diagnostics</div>
<div class=slogan style='font-size:{slogan*u}px;margin-top:{(76 if tall else 44)*u}px'>{texts["slogan"][0]}<br><b>{texts["slogan"][1]}</b></div>
<div class=line style='font-size:{38*u}px;margin-top:{(44 if tall else 30)*u}px'>{texts["line"]}</div>
<div class=facts style='gap:{18*u}px;font-size:{30*u}px;margin-top:{(48 if tall else 34)*u}px'>{facts}</div>
<img class=shot src='{picture}' style='left:{90*u}px;top:{shot*u}px;width:{(1950 if tall else 1260)*u}px'>
</main>"""


def _background(width: int, height: int) -> str:
    """The logo in the middle of a field of moments, most of them quiet."""
    pitch, cell = 160, 128
    logo = 3 * 2 * pitch - 32
    left, top = (width - logo) / 2, (height - logo) / 2
    dice = random.Random(17)
    squares = []
    columns, rows = width // pitch + 2, height // pitch + 2
    x0, y0 = left - (int(left // pitch) + 1) * pitch, top - (int(top // pitch) + 1) * pitch
    for row in range(rows):
        for column in range(columns):
            x, y = x0 + column * pitch, y0 + row * pitch
            inside = left - pitch <= x < left + logo + pitch / 2 and top - pitch <= y < top + logo + pitch / 2
            if inside:
                continue
            distance = max(abs(x + cell / 2 - width / 2) / (width / 2), abs(y + cell / 2 - height / 2) / (height / 2))
            color, opacity = COLORS["O"], 0.55
            roll = dice.random()
            if roll > 0.95:
                color, opacity = COLORS["A"], 0.75
            elif roll > 0.88:
                color, opacity = COLORS["B"], 0.55
            elif roll > 0.76:
                color, opacity = COLORS["C"], 0.6
            opacity *= max(0.0, 1.05 - 0.8 * distance)
            squares.append(f"<rect x='{x}' y='{y}' width='{cell}' height='{cell}' rx='38' fill='{color}' opacity='{opacity:.3f}'/>")
    return f"""<!doctype html><meta charset=utf-8><style>{STYLE}</style>
<main style='width:{width}px;height:{height}px'>
<svg style='position:absolute;inset:0' width={width} height={height}>{"".join(squares)}</svg>
<div style='position:absolute;left:{left}px;top:{top}px;width:{logo}px;height:{logo}px;filter:drop-shadow(0 0 120px #C8F04A55)'>{svg()}</div>
</main>"""


def _save(html: str, width: int, height: int, target: Path) -> None:
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as folder:
        page, raw = Path(folder) / "page.html", Path(folder) / "raw.png"
        page.write_text(html, encoding="utf-8")
        # Edge keeps a part of the window for itself, so the window is taller.
        subprocess.run(
            [EDGE, "--headless=new", "--disable-gpu", "--hide-scrollbars", "--force-device-scale-factor=1",
             "--allow-file-access-from-files", f"--user-data-dir={folder}/profile", f"--window-size={width},{height + 300}",
             "--virtual-time-budget=4000", f"--screenshot={raw}", page.as_uri()],
            check=True, capture_output=True, timeout=90,
        )
        target.parent.mkdir(parents=True, exist_ok=True)
        Image.open(raw).convert("RGB").crop((0, 0, width, height)).save(target, optimize=True)
    print(target)


def main() -> None:
    folder = Path(sys.argv[1]).resolve()
    for size in (300, 150, 71):
        render(size).save(folder / f"icon-{size}.png", optimize=True)
    _save(_background(3840, 2160), 3840, 2160, folder / "background-3840x2160.png")
    for language in TEXTS:
        _save(_page(language, 1440, 2160, folder), 1440, 2160, folder / language / "poster-1440x2160.png")
        _save(_page(language, 2160, 2160, folder), 2160, 2160, folder / language / "box-2160x2160.png")


if __name__ == "__main__":
    main()
