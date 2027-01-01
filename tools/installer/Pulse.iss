; Pulse Diagnostics Windows installer (Inno Setup 6)
; Produced by tools/scripts/package_beta.ps1
;
; End users double-click PulseDiagnostics-Setup-*-windows-x64.exe
; No PowerShell. No ExecutionPolicy. UAC elevation only.

#define MyAppName "Pulse Diagnostics"
#define MyAppVersion "1.7.0"
#define MyAppPublisher "Regncreative"
#define MyAppURL "https://github.com/Regncreative/PulseDiagnostics"
#define MyAppExeName "Pulse.exe"

#ifndef PulsePayloadDir
  #define PulsePayloadDir "..\..\dist\Pulse"
#endif

#ifndef PulseOutDir
  #define PulseOutDir "..\..\dist"
#endif

[Setup]
AppId={{8F3C2A91-6D4E-4B7A-9E12-7C1D0A5B4E8F}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL={#MyAppURL}
AppSupportURL={#MyAppURL}
; Upgrades keep their install folder (C:\Program Files\Pulse up to 1.6.0).
; The Start menu folder takes the new name; [InstallDelete] removes the old
; shortcuts.
DefaultDirName={autopf}\{#MyAppName}
DefaultGroupName={#MyAppName}
UsePreviousGroup=no
DisableProgramGroupPage=yes
PrivilegesRequired=admin
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir={#PulseOutDir}
OutputBaseFilename=PulseDiagnostics-Setup-{#MyAppVersion}-windows-x64
Compression=lzma2
SolidCompression=yes
; Midnight look (ADR-012): forced dark, no bevel lines, app canvas color.
; Images come from make_wizard_images.py; Setup picks the best DPI match.
WizardStyle=modern dark hidebevels
WizardBackColor=#08080A
WizardImageFile=branding\wizard-image-100.png,branding\wizard-image-125.png,branding\wizard-image-150.png,branding\wizard-image-175.png,branding\wizard-image-200.png,branding\wizard-image-250.png
WizardSmallImageFile=branding\wizard-small-image-100.png,branding\wizard-small-image-125.png,branding\wizard-small-image-150.png,branding\wizard-small-image-175.png,branding\wizard-small-image-200.png,branding\wizard-small-image-250.png
SetupLogging=yes
UninstallDisplayIcon={app}\{#MyAppExeName}
CloseApplications=yes
; Ask Explorer to refresh icons at the end of setup. Without it, an upgrade
; that changes the app icon showed a blank taskbar icon (stale icon cache).
ChangesAssociations=yes
RestartIfNeededByRun=no
MinVersion=10.0
; Setup speaks the language of Windows, as the app does (ADR-017), and English
; when it does not have that one. An upgrade must not keep the language of the
; earlier install: every install up to 1.6 was recorded as English.
ShowLanguageDialog=no
UsePreviousLanguage=no

[Languages]
; English comes first: Setup uses the first one when none matches.
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "turkish"; MessagesFile: "compiler:Languages\Turkish.isl"
Name: "french"; MessagesFile: "compiler:Languages\French.isl"

; Corrections of Inno Setup's texts on the pages Pulse shows. Turkish: buttons
; called by the wrong name and broken grammar. Both: icons that nobody chose.
[Messages]
turkish.SelectDirBrowseLabel=İlerlemek için Sonraki düğmesine tıklayın. Başka bir klasör seçmek için Göz at düğmesine tıklayın.
turkish.ReadyLabel2a=Kurulumu başlatmak için Kur düğmesine, ayarlara yeniden bakmak için Önceki düğmesine tıklayın.
turkish.ReadyLabel2b=Kurulumu başlatmak için Kur düğmesine tıklayın.
turkish.ApplicationsFound=Aşağıdaki uygulamalar, güncellenmesi gereken dosyaları kullanıyor. Kurulumun bu uygulamaları kapatmasına izin vermeniz önerilir.
turkish.ApplicationsFound2=Aşağıdaki uygulamalar, güncellenmesi gereken dosyaları kullanıyor. Kurulumun bu uygulamaları kapatmasına izin vermeniz önerilir. Kurulum bitince uygulamalar yeniden açılmaya çalışılır.
turkish.FinishedLabel=[name] bilgisayarınıza kuruldu. Uygulamayı Başlat menüsünden açabilirsiniz.
french.FinishedLabel=[name] est installé sur votre ordinateur. Vous pouvez l'ouvrir depuis le menu Démarrer.

; What Inno Setup does not bring along. Every text needs all languages:
; installer_texts_test.dart in apps/pulse_app/test checks it.
[CustomMessages]
english.InstallingRuntime=Installing Visual C++ runtime…
english.RuntimeExitCode=Visual C++ Redistributable returned exit code %1.%nPulse may still run using bundled runtime DLLs.
english.StartingService=Installing and starting PulseService…
english.ServiceFileMissing=PulseService.exe is missing from the install folder.
english.ServiceCommandFailed=Could not run PulseService --install-start.
english.ServiceNotStarted=PulseService did not start (exit code %1).%nPulse will stay Offline until the service is running.%nReboot and open Pulse from the Start menu, or re-run this installer.
english.ServiceRunning=PulseService is running.
turkish.InstallingRuntime=Pulse'ın kullandığı Visual C++ dosyaları yükleniyor…
turkish.RuntimeExitCode=Visual C++ dosyaları yüklenemedi (çıkış kodu %1).%nPulse, kendi klasöründeki dosyalarla yine de çalışabilir.
turkish.StartingService=PulseService kuruluyor ve başlatılıyor…
turkish.ServiceFileMissing=PulseService.exe kurulum klasöründe yok.
turkish.ServiceCommandFailed=PulseService --install-start komutu çalıştırılamadı.
turkish.ServiceNotStarted=PulseService başlatılamadı (çıkış kodu %1).%nHizmet çalışana kadar Pulse'ta “Bağlı değil” yazar.%nBilgisayarı yeniden başlatıp Pulse'ı Başlat menüsünden açın veya bu kurulumu yeniden çalıştırın.
turkish.ServiceRunning=PulseService çalışıyor.
french.InstallingRuntime=Installation des fichiers Visual C++ utilisés par Pulse…
french.RuntimeExitCode=Les fichiers Visual C++ n'ont pas pu être installés (code de sortie %1).%nPulse peut tout de même fonctionner avec les fichiers de son propre dossier.
french.StartingService=Installation et démarrage de PulseService…
french.ServiceFileMissing=PulseService.exe manque dans le dossier d'installation.
french.ServiceCommandFailed=Impossible d'exécuter PulseService --install-start.
french.ServiceNotStarted=PulseService n'a pas démarré (code de sortie %1).%nPulse restera « Hors ligne » tant que le service ne fonctionne pas.%nRedémarrez l'ordinateur et ouvrez Pulse depuis le menu Démarrer, ou relancez cette installation.
french.ServiceRunning=PulseService fonctionne.

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[InstallDelete]
; Leftovers from earlier versions that upgrades never removed (~41 MB):
; debug symbols shipped by an early beta, and the VC++ redistributable that
; used to be kept in the install folder after setup.
Type: files; Name: "{app}\service\PulseService.pdb"
Type: filesandordirs; Name: "{app}\redist"
; AI Integration (PulseMCP) was removed in 1.3 (ADR-013): ~100 MB of private
; Node runtime and MCP server. Running instances are closed first (see
; RegisterExtraCloseApplicationsResources); the app removes its client
; registrations on first launch.
Type: files; Name: "{app}\PulseMCP.exe"
Type: files; Name: "{app}\PulseMCP.cmd"
Type: filesandordirs; Name: "{app}\runtime"
Type: filesandordirs; Name: "{app}\mcp"
Type: files; Name: "{app}\docs\guides\ai-integration.md"
; Pictures of the old logo, which the app no longer uses since 1.7.
Type: files; Name: "{app}\data\flutter_assets\assets\branding\mark.svg"
Type: files; Name: "{app}\data\flutter_assets\assets\branding\mark.png"
Type: files; Name: "{app}\data\flutter_assets\assets\branding\app_icon_mono.svg"
; Shortcuts from 1.6.0 and earlier, when the app was called Pulse. Another
; app can be called Pulse too, so a shortcut is only removed when it opens a
; file in this install folder.
Type: files; Name: "{commonprograms}\Pulse\Pulse.lnk"; Check: ShortcutOpensInstallFolder('{commonprograms}\Pulse\Pulse.lnk')
Type: files; Name: "{commonprograms}\Pulse\Uninstall Pulse.lnk"; Check: ShortcutOpensInstallFolder('{commonprograms}\Pulse\Uninstall Pulse.lnk')
Type: dirifempty; Name: "{commonprograms}\Pulse"
Type: files; Name: "{commondesktop}\Pulse.lnk"; Check: ShortcutOpensInstallFolder('{commondesktop}\Pulse.lnk')
; The shortcut that removes Pulse is named in the language of Setup. The one of
; an earlier install in another language would stay beside it, so all names go
; and [Icons] creates the right one again.
Type: files; Name: "{group}\Uninstall {#MyAppName}.lnk"
Type: files; Name: "{group}\{#MyAppName} uygulamasını kaldır.lnk"
Type: files; Name: "{group}\Désinstaller {#MyAppName}.lnk"

[Files]
Source: "{#PulsePayloadDir}\*"; DestDir: "{app}"; Excludes: "redist\*,*.pdb"; Flags: ignoreversion recursesubdirs
; Only needed while installing: extract to the temp folder Setup cleans up.
Source: "{#PulsePayloadDir}\redist\VC_redist.x64.exe"; DestDir: "{tmp}"; Flags: deleteafterinstall
; The side panel with the slogan in that language (see ShowPanelInSetupLanguage).
Source: "branding\wizard-image-turkish-*.png"; Flags: dontcopy; Languages: turkish
Source: "branding\wizard-image-french-*.png"; Flags: dontcopy; Languages: french

[Icons]
; The app's shortcuts carry Pulse.exe's AppUserModelID (kNotificationAppName
; in apps/pulse_app/lib/platform/notification_shortcut.dart). Windows needs a
; Start menu shortcut with that id to show Pulse's notifications; without it
; the app created a second "Pulse Diagnostics" shortcut for every user (#60).
; The id also groups a pinned shortcut with the running window on the taskbar.
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; AppUserModelID: "{#MyAppName}"
Name: "{group}\{cm:UninstallProgram,{#MyAppName}}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; AppUserModelID: "{#MyAppName}"; Tasks: desktopicon

[Run]
; Launch after install — service is started in [Code] before this runs.
Filename: "{app}\{#MyAppExeName}"; \
  Description: "{cm:LaunchProgram,{#MyAppName}}"; \
  Flags: nowait postinstall skipifsilent

[UninstallRun]
Filename: "{app}\service\PulseService.exe"; \
  Parameters: "--uninstall"; \
  Flags: runhidden waituntilterminated; \
  RunOnceId: "UninstallPulseService"

[UninstallDelete]
; What the PC was used for in the last week (ADR-018). Settings and logs stay,
; as before. A link in its place is removed without following it.
Type: filesandordirs; Name: "{commonappdata}\Pulse\history"

[Code]
// WizardImageFile has one set of pictures for every language, and the side
// panel carries the slogan. Other languages than English therefore bring
// their own, wizard-image-<language>-<scale>.png, made by
// make_wizard_images.py. Setup keeps the English one if that fails.
procedure ShowPanelInSetupLanguage;
var
  Scales: array of Integer;
  Scale, I: Integer;
  FileName: String;
begin
  if ActiveLanguage = 'english' then
    Exit;
  Scales := [100, 125, 150, 175, 200, 250];
  // The smallest one that fills the panel; 164 is its width at 100 %.
  Scale := Scales[GetArrayLength(Scales) - 1];
  for I := GetArrayLength(Scales) - 1 downto 0 do
    if 164 * Scales[I] div 100 >= WizardForm.WizardBitmapImage2.Width then
      Scale := Scales[I];
  FileName := 'wizard-image-' + ActiveLanguage + '-' + IntToStr(Scale) + '.png';
  try
    ExtractTemporaryFile(FileName);
    WizardForm.WizardBitmapImage.PngImage.LoadFromFile(ExpandConstant('{tmp}\' + FileName));
    WizardForm.WizardBitmapImage2.PngImage.LoadFromFile(ExpandConstant('{tmp}\' + FileName));
  except
    Log('Could not show ' + FileName + ': ' + GetExceptionMessage);
  end;
end;

procedure InitializeWizard;
begin
  ShowPanelInSetupLanguage;
end;

// Close PulseMCP processes left by 1.2 (the status daemon and AI-client
// sessions run runtime\node.exe) so [InstallDelete] can remove them. Setup
// only checks files it installs unless told otherwise.
procedure RegisterExtraCloseApplicationsResources;
begin
  RegisterExtraCloseApplicationsResource(False, ExpandConstant('{app}\runtime\node.exe'));
  RegisterExtraCloseApplicationsResource(False, ExpandConstant('{app}\PulseMCP.exe'));
end;

{ True when the shortcut at Path (constants allowed) opens a file in this
  install folder. Used to remove the shortcuts of the old name only when they
  are ours. }
function ShortcutOpensInstallFolder(const Path: String): Boolean;
var
  Shell, Shortcut: Variant;
  ShortcutPath, Target: String;
begin
  Result := False;
  ShortcutPath := ExpandConstant(Path);
  if not FileExists(ShortcutPath) then
    Exit;
  try
    Shell := CreateOleObject('WScript.Shell');
    Shortcut := Shell.CreateShortcut(ShortcutPath);
    Target := Shortcut.TargetPath;
    Result := CompareText(ExtractFilePath(Target), AddBackslash(ExpandConstant('{app}'))) = 0;
  except
    Log('Could not read shortcut ' + ShortcutPath + ': ' + GetExceptionMessage);
  end;
  if not Result then
    Log('Keeping shortcut ' + ShortcutPath + ' (it does not open this install)');
end;

function ExecChecked(const FileName, Params, WorkDir: String; var ResultCode: Integer): Boolean;
begin
  Result := Exec(FileName, Params, WorkDir, SW_HIDE, ewWaitUntilTerminated, ResultCode);
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  ResultCode: Integer;
  Redist: String;
  ServiceExe: String;
begin
  if CurStep <> ssPostInstall then
    Exit;

  Redist := ExpandConstant('{tmp}\VC_redist.x64.exe');
  ServiceExe := ExpandConstant('{app}\service\PulseService.exe');

  { 1) Visual C++ Redistributable (quiet). 0 / 1638 / 3010 are acceptable. }
  if FileExists(Redist) then
  begin
    WizardForm.StatusLabel.Caption := CustomMessage('InstallingRuntime');
    if ExecChecked(Redist, '/install /quiet /norestart',
                   ExpandConstant('{tmp}'), ResultCode) then
    begin
      if (ResultCode <> 0) and (ResultCode <> 1638) and (ResultCode <> 3010) then
        MsgBox(FmtMessage(CustomMessage('RuntimeExitCode'), [IntToStr(ResultCode)]),
               mbInformation, MB_OK);
    end;
  end;

  { 2) Register + auto-start + start PulseService. No PowerShell. }
  WizardForm.StatusLabel.Caption := CustomMessage('StartingService');
  if not FileExists(ServiceExe) then
  begin
    MsgBox(CustomMessage('ServiceFileMissing'), mbError, MB_OK);
    Exit;
  end;

  if not ExecChecked(ServiceExe, '--install-start',
                     ExpandConstant('{app}\service'), ResultCode) then
  begin
    MsgBox(CustomMessage('ServiceCommandFailed'), mbError, MB_OK);
    Exit;
  end;

  if ResultCode <> 0 then
  begin
    MsgBox(FmtMessage(CustomMessage('ServiceNotStarted'), [IntToStr(ResultCode)]),
           mbError, MB_OK);
    Exit;
  end;

  WizardForm.StatusLabel.Caption := CustomMessage('ServiceRunning');
end;

{ Uninstall: close Pulse.exe from this install folder first. CloseApplications
  only applies to Setup, so a Pulse running in the tray kept running after
  the uninstall (its files were left for the next restart). AppMutex would
  only ask the user to close it, and would also block upgrades. Only this
  folder's Pulse.exe is closed; copies elsewhere are left alone. }
procedure ClosePulseFromInstallFolder;
var
  Locator, Service, Processes, Process: Variant;
  AppExe, Query: String;
  I: Integer;
begin
  AppExe := ExpandConstant('{app}\{#MyAppExeName}');
  { WQL string literals need doubled backslashes. }
  StringChangeEx(AppExe, '\', '\\', True);
  Query := 'SELECT ProcessId FROM Win32_Process WHERE ExecutablePath = ''' + AppExe + '''';
  try
    Locator := CreateOleObject('WbemScripting.SWbemLocator');
    Service := Locator.ConnectServer('.', 'root\CIMV2');
    Processes := Service.ExecQuery(Query);
    for I := 0 to Processes.Count - 1 do
    begin
      Process := Processes.ItemIndex(I);
      Log('Closing Pulse.exe (PID ' +
          IntToStr(Process.Properties_.Item('ProcessId').Value) +
          ') before uninstall');
      { Late-bound like VBScript; ExecMethod_ without input parameters
        fails here with "Invalid parameter". 0 is the exit code. }
      Process.Terminate(0);
    end;
    if Processes.Count > 0 then
      Sleep(1000);  { Let Windows release the closed process's files. }
  except
    Log('Could not close Pulse.exe before uninstall: ' + GetExceptionMessage);
  end;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if CurUninstallStep = usUninstall then
    ClosePulseFromInstallFolder;
end;
