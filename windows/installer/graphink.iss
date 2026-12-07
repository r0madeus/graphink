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
  #define MyOutputBaseFilename "Graphink-" + MyAppVersion + "-windows-x64-setup"
#endif

[Setup]
AppId={{B8F4E7A2-6D1C-4A9E-9F3B-2C8E5A7D1B4F}
AppName=Graphink
AppVersion={#MyAppVersion}
AppVerName=Graphink {#MyAppVersion}
AppPublisher=r0madeus
AppPublisherURL=https://github.com/r0madeus/graphink
AppSupportURL=https://github.com/r0madeus/graphink/issues
AppUpdatesURL=https://github.com/r0madeus/graphink/releases
DefaultDirName={autopf}\Graphink
DefaultGroupName=Graphink
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir={#MyOutputDir}
OutputBaseFilename={#MyOutputBaseFilename}
SetupIconFile=..\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\graphink.exe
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
Name: "{autoprograms}\Graphink"; Filename: "{app}\graphink.exe"
Name: "{autodesktop}\Graphink"; Filename: "{app}\graphink.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\graphink.exe"; Description: "{cm:LaunchProgram,Graphink}"; Flags: nowait postinstall skipifsilent
