; Kliplab - installatie (Inno Setup 6). Wordt gebouwd door .github/workflows/kliplab.yml.
; Installeert voor alleen deze gebruiker (geen beheerdersrechten nodig) in %LOCALAPPDATA%\Programs\Kliplab,
; op dezelfde plek als eerdere versies. Opnames, clips en instellingen blijven altijd staan.

#ifndef Versie
  #define Versie "0.0.0"
#endif
#ifndef Pak
  #define Pak "..\..\pak"
#endif

[Setup]
AppId={{6C2B7E1A-4F0D-4B6E-9A51-6B1E5C3D8A42}
AppName=Kliplab
AppVersion={#Versie}
AppVerName=Kliplab {#Versie}
AppPublisher=Freddy den Haan
AppPublisherURL=https://freddydenhaan.com/kliplab/
AppSupportURL=https://freddydenhaan.com/kliplab/
AppUpdatesURL=https://freddydenhaan.com/kliplab/
AppCopyright=Freddy den Haan 2026 - alle rechten voorbehouden
VersionInfoVersion={#Versie}
VersionInfoProductName=Kliplab
VersionInfoDescription=Kliplab installatie
DefaultDirName={localappdata}\Programs\Kliplab
DisableDirPage=yes
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
OutputDir={#Pak}\..\dist
OutputBaseFilename=Kliplab-Setup-{#Versie}
SetupIconFile={#Pak}\app\Kliplab.ico
UninstallDisplayIcon={app}\Kliplab.exe
UninstallDisplayName=Kliplab
WizardStyle=modern
Compression=lzma2
SolidCompression=yes
CloseApplications=no
LicenseFile={#Pak}\LICENSE.txt

[Languages]
Name: "nl"; MessagesFile: "compiler:Languages\Dutch.isl"
Name: "en"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "bureaublad"; Description: "Snelkoppeling op het bureaublad"; GroupDescription: "Extra:"

[InstallDelete]
; Oude bestanden uit eerdere versies (reservekopieen, oude namen, oude verwijderaar).
Type: files; Name: "{app}\app\*-reserve.ps1"
Type: files; Name: "{app}\app\Stream-app.ico"
Type: files; Name: "{app}\app\Stream-app-logo.png"
Type: files; Name: "{app}\Kliplab verwijderen.exe"

[Files]
Source: "{#Pak}\Kliplab.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Pak}\LICENSE.txt"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#Pak}\app\*"; DestDir: "{app}\app"; Flags: ignoreversion recursesubdirs

[Icons]
Name: "{userprograms}\Kliplab"; Filename: "{app}\Kliplab.exe"; WorkingDir: "{app}\app"; Comment: "Van stream naar clips"; AppUserModelID: "FreddyDenHaan.Kliplab"
Name: "{userdesktop}\Kliplab"; Filename: "{app}\Kliplab.exe"; WorkingDir: "{app}\app"; AppUserModelID: "FreddyDenHaan.Kliplab"; Tasks: bureaublad

[Run]
Filename: "{sys}\WindowsPowerShell\v1.0\powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File ""{app}\app\na-installatie.ps1"" -Map ""{app}"""; Flags: runhidden waituntilterminated; StatusMsg: "Kliplab instellen..."
Filename: "{app}\Kliplab.exe"; Description: "Kliplab nu openen"; Flags: postinstall nowait skipifsilent

[UninstallRun]
Filename: "{sys}\WindowsPowerShell\v1.0\powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File ""{app}\app\verwijderen.ps1"" -Map ""{app}"""; Flags: runhidden waituntilterminated; RunOnceId: "KliplabOpruimen"

[Code]
// Eerdere versies (1.1 t/m 1.4) gebruikten een andere installer. Die laten we niet als tweede
// "Kliplab" in Apps staan: de oude verwijder-regel wordt weggehaald als hij naar de oude verwijderaar wijst.
procedure CurStepChanged(CurStep: TSetupStep);
var
  Oud: String;
begin
  if CurStep = ssPostInstall then
  begin
    if RegQueryStringValue(HKCU, 'Software\Microsoft\Windows\CurrentVersion\Uninstall\Kliplab', 'UninstallString', Oud) then
      if Pos('verwijderen.exe', Lowercase(Oud)) > 0 then
        RegDeleteKeyIncludingSubkeys(HKCU, 'Software\Microsoft\Windows\CurrentVersion\Uninstall\Kliplab');
  end;
end;
