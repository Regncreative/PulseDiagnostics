# Pulse Windows installer

End-user deliverable is built with **Inno Setup 6**:

```text
tools/installer/Pulse.iss  →  dist/PulseDiagnostics-Setup-1.7.0-windows-x64.exe
```

## Behavior

1. UAC elevation (`PrivilegesRequired=admin`)
2. Install files under `%ProgramFiles%\Pulse`
3. Quiet `VC_redist.x64.exe` when present
4. `PulseService.exe --install-start` (SCM register + start + verify RUNNING)
5. Launch `Pulse.exe`

No PowerShell scripts are required for installation.

## Build

```powershell
.\tools\scripts\package_beta.ps1
```

Requires `ISCC.exe` (Inno Setup 6).

Requires Inno Setup **6.7 or later** for the dark wizard style.

## Languages

Setup speaks the language of Windows, English when it does not have that one ([ADR-017](../../docs/architecture/decisions/ADR-017-language-support.md)). It asks nothing, and an upgrade does not keep the language of the install before it. `/LANG=turkish`, `/LANG=french` or `/LANG=english` chooses one by hand.

Most texts come with Inno Setup. `[Messages]` in `Pulse.iss` corrects some of them, and `[CustomMessages]` holds Pulse's own. `apps/pulse_app/test/installer_texts_test.dart` fails when a text lacks a language: the Inno Setup compiler does not notice.

To add a language: its `.isl` file in `[Languages]`, a line for each of `[CustomMessages]`, the name of the *Uninstall* shortcut in `[InstallDelete]`, the slogan in `make_wizard_images.py`, and its pictures in `[Files]`.

## Branding

The wizard uses the Midnight look (forced dark style, `#08080A` background,
Pulse logo). Images live in `branding/` and are generated, not drawn by
hand:

```powershell
python tools\installer\make_wizard_images.py
```

The script writes one side-panel and one small image per DPI scale (100–250 %)
from the app's theme colors, the logo in `tools/branding/pulse_logo.py` and the
bundled Geist font (requires Pillow).
