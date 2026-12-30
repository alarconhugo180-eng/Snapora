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
ShowLanguageDialog=no

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "russian"; MessagesFile: "compiler:Languages\Russian.isl"

[Files]
Source: "{#ReleaseDir}\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion

[Icons]
Name: "{userprograms}\Snapora"; Filename: "{app}\Snapora.exe"

[Registry]
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueName: "Snapora"; ValueType: none; Flags: uninsdeletevalue

[Run]
Filename: "{app}\Snapora.exe"; Description: "{cm:LaunchProgram,Snapora}"; Flags: postinstall nowait skipifsilent

[UninstallDelete]
Type: files; Name: "{userdesktop}\Snapora.lnk"

[Code]
var
  DesktopShortcut: TNewCheckBox;

procedure CurPageChanged(CurPageID: Integer);
begin
  if (CurPageID <> wpFinished) or WizardSilent or
     (DesktopShortcut <> nil) or not WizardForm.RunList.Visible then
    Exit;

  DesktopShortcut := TNewCheckBox.Create(WizardForm);
  with WizardForm.RunList do
  begin
    DesktopShortcut.Parent := Parent;
    DesktopShortcut.SetBounds(Left, Top, Width, ScaleY(20));
    Height := Height - ScaleY(24);
    Top := Top + ScaleY(24);
  end;
  DesktopShortcut.Caption := ExpandConstant('{cm:CreateDesktopIcon}');
  DesktopShortcut.Checked := False;
end;

function NextButtonClick(CurPageID: Integer): Boolean;
begin
  Result := True;
  if (CurPageID <> wpFinished) or (DesktopShortcut = nil) then
    Exit;
  if DesktopShortcut.Checked then
  begin
    try
      CreateShellLink(ExpandConstant('{userdesktop}\Snapora.lnk'), 'Snapora',
        ExpandConstant('{app}\Snapora.exe'), '', ExpandConstant('{app}'),
        '', 0, SW_SHOWNORMAL);
    except
      MsgBox(GetExceptionMessage, mbError, MB_OK);
      Result := False;
    end;
  end;
end;
