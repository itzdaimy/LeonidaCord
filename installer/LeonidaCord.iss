#ifndef PayloadDir
  #error Specify /DPayloadDir=<absolute path to the Release build directory>
#endif

#define SetupLock "LeonidaCordSetup"

[Setup]
AppId={{703ECB6E-E526-4AE2-A86F-69609C146E65}
AppName=LeonidaCord
AppVersion=1.0.2
DefaultDirName={localappdata}\Programs\LeonidaCord
DefaultGroupName=LeonidaCord
DisableDirPage=yes
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
WizardStyle=modern
OutputDir=..\bin
#ifdef BundleVise
OutputBaseFilename=LeonidaCord-Setup
#else
OutputBaseFilename=LeonidaCord-Basic-Setup
#endif
Compression=lzma2
SolidCompression=yes
CloseApplications=no
SetupMutex={#SetupLock}
AppMutex=Local\LeonidaCord-1580938487501168728
UninstallDisplayIcon={app}\LeonidaCord.exe
SetupLogging=yes

[Files]
Source: "{#PayloadDir}\LeonidaCord.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\LICENSE"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\THIRD_PARTY_NOTICES.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "manage-hook.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "manage-hook.ps1"; Flags: dontcopy
Source: "..\scripts\larp-user.ps1"; Flags: dontcopy
#ifdef BundleVise
Source: "{#PayloadDir}\LeonidaCordVise.asi"; Flags: dontcopy
Source: "..\documentation\VISE.md"; DestDir: "{app}"; Flags: ignoreversion
#endif

[InstallDelete]
Type: files; Name: "{app}\discord_partner_sdk.dll"

[UninstallDelete]
Type: files; Name: "{app}\LeonidaCord.log"

[Code]
var
  LarpPage: TInputDirWizardPage;
  IntegrationError: String;

function QuoteArgument(Value: String): String;
begin
  if Copy(Value, Length(Value), 1) = '\' then
    Value := Value + '\';
  Result := '"' + Value + '"';
end;

function RunHookTool(const Action, Directory, LarpFolder: String): String;
var
  Params: String;
  ExitCode: Integer;
  LineIndex: Integer;
  Output: TExecOutput;
begin
  Params := '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File ' +
    QuoteArgument(Directory + '\manage-hook.ps1') + ' ' + Action + ' ' +
    QuoteArgument(ExpandConstant('{app}'));
  if Action <> 'Remove' then
    Params := Params + ' ' + QuoteArgument(LarpFolder);

  if not ExecAndCaptureOutput(ExpandConstant('{sys}\WindowsPowerShell\v1.0\powershell.exe'),
    Params, Directory, SW_HIDE, ewWaitUntilTerminated, ExitCode, Output) then
    Result := 'Could not start the Larp integration tool. ' + SysErrorMessage(ExitCode)
  else if ExitCode = 0 then begin
    Result := '';
    for LineIndex := 0 to GetArrayLength(Output.StdOut) - 1 do
      Log(Output.StdOut[LineIndex]);
  end
  else if GetArrayLength(Output.StdErr) > 0 then
    Result := Output.StdErr[0]
  else
    Result := 'The Larp integration tool stopped with exit code ' + IntToStr(ExitCode) + '.';
  if Result <> '' then
    Log(Result);
end;

procedure InitializeWizard;
begin
  LarpPage := CreateInputDirPage(wpSelectDir, 'Select your Larp folder',
    'Choose the folder you launch GTA VI from.',
    'Select the folder containing series-x.cmd and series-s.cmd.', False, '');
  LarpPage.Add('Larp folder');
  LarpPage.Values[0] := ExpandConstant('{param:LARP|}');
  if LarpPage.Values[0] = '' then
    LarpPage.Values[0] := GetPreviousData('LarpFolder', '');
end;

function UpdateReadyMemo(Space, NewLine, MemoUserInfoInfo, MemoDirInfo, MemoTypeInfo,
  MemoComponentsInfo, MemoGroupInfo, MemoTasksInfo: String): String;
begin
  Result := 'Larp folder' + NewLine + Space + LarpPage.Values[0];
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  ExtractTemporaryFile('manage-hook.ps1');
  ExtractTemporaryFile('larp-user.ps1');
#ifdef BundleVise
  ExtractTemporaryFile('LeonidaCordVise.asi');
#endif
  Result := RunHookTool('Check', ExpandConstant('{tmp}'), LarpPage.Values[0]);
end;

procedure CurStepChanged(CurStep: TSetupStep);
begin
  if CurStep = ssPostInstall then begin
    try
      IntegrationError := RunHookTool('Apply', ExpandConstant('{tmp}'), LarpPage.Values[0]);
    except
      IntegrationError := GetExceptionMessage;
      Log(IntegrationError);
    end;
    if IntegrationError <> '' then
      SuppressibleMsgBox('Setup could not update the Larp integration.' + #13#10#13#10 +
        IntegrationError, mbError, MB_OK, IDOK);
  end;
end;

procedure CurPageChanged(CurPageID: Integer);
begin
  if (CurPageID = wpFinished) and (IntegrationError <> '') then begin
    WizardForm.FinishedHeadingLabel.Caption := 'Larp integration could not be updated';
    WizardForm.FinishedLabel.Caption := IntegrationError + #13#10#13#10 +
      'Resolve the error and rerun setup.';
  end else if CurPageID = wpFinished then begin
    WizardForm.FinishedLabel.Caption := WizardForm.FinishedLabel.Caption + #13#10#13#10 +
      'To change your Discord image or gameplay text, edit leonidacord.ini beside options.ini in your Larp folder.';
  end;
end;

function GetCustomSetupExitCode: Integer;
begin
  Result := 0;
  if IntegrationError <> '' then
    Result := 9;
end;

procedure RegisterPreviousData(PreviousDataKey: Integer);
begin
  SetPreviousData(PreviousDataKey, 'LarpFolder', LarpPage.Values[0]);
end;

function InitializeUninstall: Boolean;
begin
  Result := not CheckForMutexes('{#SetupLock}');
  if Result then
    CreateMutex('{#SetupLock}')
  else
    SuppressibleMsgBox('Close LeonidaCord Setup before uninstalling.', mbError, MB_OK, IDOK);
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  ErrorText: String;
begin
  if CurUninstallStep = usUninstall then begin
    ErrorText := RunHookTool('Remove', ExpandConstant('{app}'), '');
    if ErrorText <> '' then
      RaiseException(ErrorText);
  end;
end;
