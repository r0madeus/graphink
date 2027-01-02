#ifndef MyAppVersion
  #define MyAppVersion "0.2.1"
#endif

#ifndef MySourceDir
  #define MySourceDir "..\..\build\windows\x64\runner\Release"
#endif

#ifndef MyOutputDir
  #define MyOutputDir "..\..\build\windows\installer"
#endif

#ifndef MyOutputBaseFilename
  #define MyOutputBaseFilename "Locus-" + MyAppVersion + "-windows-x64-setup"
#endif

[Setup]
AppId={{B8F4E7A2-6D1C-4A9E-9F3B-2C8E5A7D1B4F}
AppName=Locus
AppVersion={#MyAppVersion}
AppVerName=Locus {#MyAppVersion}
AppPublisher=r0madeus
AppPublisherURL=https://github.com/r0madeus/locus
AppSupportURL=https://github.com/r0madeus/locus/issues
AppUpdatesURL=https://github.com/r0madeus/locus/releases
DefaultDirName={autopf}\Locus
DefaultGroupName=Locus
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir={#MyOutputDir}
OutputBaseFilename={#MyOutputBaseFilename}
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\locus.exe
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
CloseApplications=force

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "turkish"; MessagesFile: "compiler:Languages\Turkish.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#MySourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Locus"; Filename: "{app}\locus.exe"
Name: "{autodesktop}\Locus"; Filename: "{app}\locus.exe"; Tasks: desktopicon

[Registry]
Root: HKA; Subkey: "Software\Classes\locus"; ValueType: string; ValueName: ""; ValueData: "URL:Locus Protocol"; Flags: uninsdeletekey
Root: HKA; Subkey: "Software\Classes\locus"; ValueType: string; ValueName: "URL Protocol"; ValueData: ""
Root: HKA; Subkey: "Software\Classes\locus\DefaultIcon"; ValueType: string; ValueName: ""; ValueData: "{app}\locus.exe,0"
Root: HKA; Subkey: "Software\Classes\locus\shell\open\command"; ValueType: string; ValueName: ""; ValueData: """{app}\locus.exe"" ""%1"""

[Run]
Filename: "{app}\locus.exe"; Description: "{cm:LaunchProgram,Locus}"; Flags: nowait postinstall skipifsilent
