# Branding

The Pulse logo as vector files. [`docs/branding/BRANDING.md`](../docs/branding/BRANDING.md) describes the logo and how to use it.

| Path | Contents |
|---|---|
| [`logo/app_icon.svg`](logo/app_icon.svg) | Logo |
| [`logo/app_icon_mono.svg`](logo/app_icon_mono.svg) | Logo in one color; takes the text color |

Both are generated. To change the logo, edit `tools/branding/pulse_logo.py` and run:

```bash
python tools/branding/make_app_icons.py
python tools/installer/make_wizard_images.py
```
