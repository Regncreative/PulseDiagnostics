# BUILD

## Prerequisites

- Windows 10 1809+ / Windows 11
- Visual Studio 2022+ or Build Tools with MSVC + CMake + Windows SDK
- Flutter 3.50.4 or a newer stable version on `PATH` or `C:\Users\<you>\flutter\bin`
- Git

## Build PulseService

```powershell
# From a "x64 Native Tools" / VsDevCmd prompt:
cmake -S service/pulse_service -B build/service -G Ninja -DCMAKE_BUILD_TYPE=Debug
cmake --build build/service
```

Outputs:

- `build/service/PulseService.exe`
- `build/service/pulse_wire_tests.exe`
- `build/service/pulse_ipc_ping.exe`

Run tests:

```powershell
.\build\service\pulse_wire_tests.exe
```

## Build Flutter app

```powershell
cd apps/pulse_app
flutter pub get
flutter build windows --debug
# or
flutter run -d windows
```

## Package release (installer)

```powershell
.\tools\scripts\package_beta.ps1
```

Produces `dist\PulseDiagnostics-Setup-1.7.0-windows-x64.exe`, `dist\Pulse\`, and `dist\PulseDiagnostics-1.7.0-windows-x64.zip`. See [docs/architecture/25-beta-release.md](docs/architecture/25-beta-release.md) and [docs/releases/v1.6.3.md](docs/releases/v1.6.3.md).

## Package Microsoft Store (MSIX)

```powershell
.\tools\scripts\package_msix_store.ps1
```

Produces Store-ready `dist\msix\PulseDiagnostics-1.7.0-Store.msixupload` (unsigned; Partner Center re-signs). Identity must match Partner Center — see [docs/guides/microsoft-store.md](docs/guides/microsoft-store.md).

## Install service (optional)

```powershell
# Elevated PowerShell
.\build\service\PulseService.exe --install
Start-Service PulseService
```

Uninstall:

```powershell
.\build\service\PulseService.exe --uninstall
```

Prefer `--console` during development.
