"""Generates the Midnight-branded Inno Setup wizard images.

Outputs PNGs next to Pulse.iss under branding/:
  wizard-image-<scale>.png          welcome / finish side panel
  wizard-image-turkish-<scale>.png  the same with the Turkish slogan; Pulse.iss
                                    shows it by the name of its language
  wizard-image-french-<scale>.png   the same in French
  wizard-small-image-<scale>.png    top-right logo on inner pages

Sizes follow Inno Setup's modern wizard (164x314 and 55x55 at 100 %), one file
per DPI scale so Setup can pick the sharpest. Colors and fonts come from the
app's Midnight theme (ADR-012) and bundled Geist font.

Usage:  python tools/installer/make_wizard_images.py
Requires Pillow.
"""

import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "branding"))
import pulse_logo  # noqa: E402  (needs the path above)

OUT_DIR = Path(__file__).resolve().parent / "branding"
FONTS = ROOT / "apps" / "pulse_app" / "assets" / "fonts"

# Midnight tokens (apps/pulse_app/lib/app/theme/pulse_theme.dart).
CANVAS = (8, 8, 10)
SURFACE = (17, 17, 20)
LIME = (200, 240, 74)
TEXT_PRIMARY = (244, 244, 245)
TEXT_SECONDARY = (161, 161, 170)
NEUTRAL_BAR = (46, 46, 52)
ERROR = (255, 107, 107)
WARNING = (255, 178, 36)

# Modern wizard image sizes at 100 % DPI.
SIDE_SIZE = (164, 314)
SMALL_SIZE = (55, 55)
SCALES = (100, 125, 150, 175, 200, 250)

# Activity strip on the side panel: 0 = idle slice; colored slices mirror the
# Timeline overview (only problems get color).
ACTIVITY = [0, 1, 0, 0, 2, 0, 1, 0, 0, 3, 0, 0, 1, 0, 2, 0, 0, 4]
ACTIVITY_COLORS = {9: WARNING, 17: ERROR}

SUPERSAMPLE = 4

# The slogan on the side panel, by the middle part of the file name.
SLOGANS = {
    "": ("See what Windows", "is really doing."),
    "turkish-": ("Windows'un gerçekte", "ne yaptığını görün."),
    "french-": ("Voyez ce que Windows", "fait vraiment."),
}


def paste_logo(img, center, size):
    """Puts the logo on img, already at its final size, with its edges sharp."""
    logo = pulse_logo.render(size)
    corner = tuple(round(c - size / 2) for c in center)
    img.paste(logo, corner, logo)


def side_image(scale, slogan):
    w, h = (round(v * scale / 100) for v in SIDE_SIZE)
    s = SUPERSAMPLE
    img = Image.new("RGBA", (w * s, h * s), CANVAS + (255,))

    # Soft lime glow behind the logo.
    glow = Image.new("RGBA", img.size, (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    cx, cy, gr = w * s / 2, h * s * 0.36, w * s * 0.42
    gd.ellipse((cx - gr, cy - gr, cx + gr, cy + gr), fill=LIME + (46,))
    glow = glow.filter(ImageFilter.GaussianBlur(w * s * 0.16))
    img = Image.alpha_composite(img, glow)

    draw = ImageDraw.Draw(img)
    title_font = ImageFont.truetype(str(FONTS / "Geist-Bold.ttf"), round(w * s * 0.2))
    name_font = ImageFont.truetype(str(FONTS / "Geist-Medium.ttf"), round(w * s * 0.1))
    tag_font = ImageFont.truetype(str(FONTS / "Geist-Medium.ttf"), round(w * s * 0.068))
    draw.text((w * s / 2, h * s * 0.54), "Pulse", font=title_font, fill=TEXT_PRIMARY, anchor="mm")
    draw.text((w * s / 2, h * s * 0.61), "Diagnostics", font=name_font, fill=LIME, anchor="mm")
    for i, line in enumerate(slogan):
        draw.text(
            (w * s / 2, h * s * (0.68 + i * 0.045)),
            line,
            font=tag_font,
            fill=TEXT_SECONDARY,
            anchor="mm",
        )

    # Activity strip near the bottom.
    bars = len(ACTIVITY)
    margin = w * s * 0.14
    gap = w * s * 0.012
    bar_w = (w * s - 2 * margin - gap * (bars - 1)) / bars
    base = h * s * 0.9
    unit_h = h * s * 0.012
    for i, level in enumerate(ACTIVITY):
        x = margin + i * (bar_w + gap)
        height = max(unit_h * 0.6, level * unit_h * 1.6)
        color = ACTIVITY_COLORS.get(i)
        fill = color if color else NEUTRAL_BAR
        draw.rounded_rectangle((x, base - height, x + bar_w, base), radius=bar_w * 0.25, fill=fill)

    img = img.resize((w, h), Image.LANCZOS)
    paste_logo(img, (w / 2, h * 0.36), round(w * 0.34))
    return img.convert("RGB")


def small_image(scale):
    w, h = (round(v * scale / 100) for v in SMALL_SIZE)
    img = Image.new("RGBA", (w, h), CANVAS + (255,))
    paste_logo(img, (w / 2, h / 2), round(w * 0.8))
    return img.convert("RGB")


def main():
    OUT_DIR.mkdir(exist_ok=True)
    for scale in SCALES:
        for name, slogan in SLOGANS.items():
            side_image(scale, slogan).save(OUT_DIR / f"wizard-image-{name}{scale}.png", optimize=True)
        small_image(scale).save(OUT_DIR / f"wizard-small-image-{scale}.png", optimize=True)
    print(f"Wrote {len(SCALES) * (len(SLOGANS) + 1)} images to {OUT_DIR}")


if __name__ == "__main__":
    main()
