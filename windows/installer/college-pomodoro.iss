; College Pomodoro — Windows installer (Inno Setup 6).
; Build: iscc /DAppVersion=1.5.0 windows\installer\college-pomodoro.iss
; Installs for the current user only (no admin prompt) into %LOCALAPPDATA%\Programs\College Pomodoro,
; adds a Start menu entry, an optional desktop shortcut and an uninstaller.
; Study data stays in %APPDATA%\College Pomodoro and is never removed by setup or uninstall.
; Later versions are installed by the app itself (Settings → Check update), which swaps the exe in place.

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif

[Setup]
AppId={{6F1C2B7E-3D4A-4E8B-9C21-5A7D0E9B4C13}
AppName=College Pomodoro
AppVersion={#AppVersion}
AppVerName=College Pomodoro {#AppVersion}
AppPublisher=College Pomodoro
AppPublisherURL=https://manuelrdev.github.io/college-pomodoro/
DefaultDirName={localappdata}\Programs\College Pomodoro
DisableProgramGroupPage=yes
DisableDirPage=auto
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir=..\..\dist
OutputBaseFilename=CollegePomodoro-Setup-x64
SetupIconFile=..\assets\icon.ico
UninstallDisplayIcon={app}\college-pomodoro.exe
UninstallDisplayName=College Pomodoro
WizardStyle=modern
Compression=lzma2
SolidCompression=yes
CloseApplications=yes
RestartApplications=no

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; GroupDescription: "Shortcuts:"

[Files]
Source: "..\target\release\college-pomodoro.exe"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{autoprograms}\College Pomodoro"; Filename: "{app}\college-pomodoro.exe"
Name: "{autodesktop}\College Pomodoro"; Filename: "{app}\college-pomodoro.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\college-pomodoro.exe"; Description: "Open College Pomodoro"; Flags: nowait postinstall skipifsilent

[UninstallDelete]
Type: files; Name: "{app}\college-pomodoro.old.exe"
Type: files; Name: "{app}\college-pomodoro.new.exe"
