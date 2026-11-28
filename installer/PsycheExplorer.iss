; Windows installer for PsycheExplorer (Inno Setup).
; Build: ISCC.exe /DAppVersion=1.6.1 /DSourceDir=<staged Release folder> installer\PsycheExplorer.iss

#ifndef AppVersion
  #define AppVersion "1.6.1"
#endif
#ifndef SourceDir
  #define SourceDir "..\build\windows\x64\runner\Release"
#endif

[Setup]
AppId={{6B3F2C1E-8E4A-4D2B-9C7F-5A1E2D3C4B5A}
AppName=PsycheExplorer
AppVersion={#AppVersion}
AppPublisher=DakaGoa
AppPublisherURL=https://github.com/DakaGoa/PsycheExplorer
AppSupportURL=https://github.com/DakaGoa/PsycheExplorer/issues
DefaultDirName={autopf}\PsycheExplorer
DefaultGroupName=PsycheExplorer
DisableProgramGroupPage=yes
; Per-user install by default: no admin rights needed.
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
LicenseFile=..\LICENSE
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\psyche_explorer.exe
OutputDir=..\dist
OutputBaseFilename=PsycheExplorer-{#AppVersion}-Windows-Setup
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\PsycheExplorer"; Filename: "{app}\psyche_explorer.exe"
Name: "{autodesktop}\PsycheExplorer"; Filename: "{app}\psyche_explorer.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\psyche_explorer.exe"; Description: "{cm:LaunchProgram,PsycheExplorer}"; Flags: nowait postinstall skipifsilent
