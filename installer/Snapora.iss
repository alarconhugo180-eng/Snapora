#ifndef ReleaseDir
  #define ReleaseDir "..\build\windows\x64\runner\Release"
#endif
#define AppVersion GetFileVersion(ReleaseDir + "\Snapora.exe")

[Setup]
SetupIconFile=..\windows\runner\resources\snapora.ico
AppId=Snapora.Desktop
AppName=Snapora
AppVersion={#AppVersion}
DefaultDirName={localappdata}\Programs\Snapora
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir=..\build\installer
OutputBaseFilename=SnaporaSetup
UninstallDisplayIcon={app}\Snapora.exe
Compression=lzma2
SolidCompression=yes

[Files]
Source: "{#ReleaseDir}\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion

[Icons]
Name: "{userprograms}\Snapora"; Filename: "{app}\Snapora.exe"

[Registry]
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueName: "Snapora"; ValueType: none; Flags: uninsdeletevalue
