#ifndef PayloadDir
  #error Specify /DPayloadDir=<absolute path to the Release build directory>
#endif

#define SetupLock "LeonidaCordSetup"

[Setup]
AppId={{703ECB6E-E526-4AE2-A86F-69609C146E65}
AppName=LeonidaCord
AppVersion=1.1.1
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
Source: "{#PayloadDir}\LeonidaCord.exe"; DestDir: "{app}\repair"; Flags: ignoreversion
Source: "{#PayloadDir}\LeonidaCordPresence.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#PayloadDir}\leonidacord-doctor.exe"; Flags: dontcopy
Source: "{#PayloadDir}\leonidacord-doctor.exe"; DestDir: "{app}\repair"; Flags: ignoreversion
Source: "{#PayloadDir}\LeonidaCordVodka.dll"; Flags: dontcopy
Source: "{#PayloadDir}\LeonidaCordVodka.dll"; DestDir: "{app}\repair"; Flags: ignoreversion
Source: "..\LICENSE"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\THIRD_PARTY_NOTICES.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "manage-hook.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "manage-hook.ps1"; Flags: dontcopy
Source: "leonidacord.example.ini"; DestDir: "{app}"; Flags: ignoreversion
Source: "leonidacord.example.ini"; Flags: dontcopy
Source: "..\scripts\larp-user.ps1"; DestDir: "{app}"; Flags: ignoreversion
Source: "..\scripts\larp-user.ps1"; Flags: dontcopy
#ifdef BundleVise
Source: "{#PayloadDir}\LeonidaCordVise.asi"; Flags: dontcopy
Source: "{#PayloadDir}\LeonidaCordVise.asi"; DestDir: "{app}\repair"; Flags: ignoreversion
Source: "..\documentation\VISE.md"; DestDir: "{app}"; Flags: ignoreversion
#endif

[InstallDelete]
Type: files; Name: "{app}\discord_partner_sdk.dll"
#ifndef BundleVise
Type: files; Name: "{app}\repair\LeonidaCordVise.asi"
#endif

[UninstallDelete]
Type: files; Name: "{app}\LeonidaCord.log"

[Code]
var
  LauncherPage: TInputOptionWizardPage;
  LarpPage: TInputDirWizardPage;
  VodkaPage: TInputDirWizardPage;
  LmbPage: TInputDirWizardPage;
  TequilaPage: TInputDirWizardPage;
  IntegrationError: String;

function QuoteArgument(Value: String): String;
begin
  if Copy(Value, Length(Value), 1) = '\' then
    Value := Value + '\';
  Result := '"' + Value + '"';
end;

function RunHookTool(const Action, Directory: String): String;
var
  Params: String;
  ExitCode: Integer;
  LineIndex: Integer;
  Output: TExecOutput;
begin
  Params := '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File ' +
    QuoteArgument(Directory + '\manage-hook.ps1') + ' ' + Action + ' ' +
    QuoteArgument(ExpandConstant('{app}'));
  if Action <> 'Remove' then begin
    if LauncherPage.Values[0] then
      Params := Params + ' -LarpDirectory ' + QuoteArgument(Trim(LarpPage.Values[0]));
    if LauncherPage.Values[1] then
      Params := Params + ' -VodkaDirectory ' + QuoteArgument(Trim(VodkaPage.Values[0]));
    if LauncherPage.Values[2] then
      Params := Params + ' -LmbDirectory ' + QuoteArgument(Trim(LmbPage.Values[0]));
    if LauncherPage.Values[3] then
      Params := Params + ' -TequilaDirectory ' + QuoteArgument(Trim(TequilaPage.Values[0]));
  end;

  if not ExecAndCaptureOutput(ExpandConstant('{sys}\WindowsPowerShell\v1.0\powershell.exe'),
    Params, Directory, SW_HIDE, ewWaitUntilTerminated, ExitCode, Output) then
    Result := 'Could not start the launcher integration tool. ' + SysErrorMessage(ExitCode)
  else if ExitCode = 0 then begin
    Result := '';
    for LineIndex := 0 to GetArrayLength(Output.StdOut) - 1 do
      Log(Output.StdOut[LineIndex]);
  end
  else if GetArrayLength(Output.StdErr) > 0 then
    Result := Output.StdErr[0]
  else
    Result := 'The launcher integration tool stopped with exit code ' + IntToStr(ExitCode) + '.';
  if Result <> '' then
    Log(Result);
end;

procedure InitializeWizard;
begin
  LauncherPage := CreateInputOptionPage(wpSelectDir, 'Choose launchers',
    'Select the launchers you use for GTA VI.',
    'You can select more than one. Clearing a previously selected launcher removes its LeonidaCord integration.',
    False, False);
  LauncherPage.Add('Larp');
  LauncherPage.Add('Vodka');
  LauncherPage.Add('LarpMoreBetter');
  LauncherPage.Add('Tequila');

  LarpPage := CreateInputDirPage(LauncherPage.ID, 'Select your Larp folder',
    'Choose the folder you launch GTA VI from.',
    'Select the folder containing series-x.cmd and series-s.cmd.', False, '');
  LarpPage.Add('Larp folder');
  LarpPage.Values[0] := ExpandConstant('{param:LARP|}');
  if LarpPage.Values[0] = '' then
    LarpPage.Values[0] := GetPreviousData('LarpFolder', '');
  LauncherPage.Values[0] := LarpPage.Values[0] <> '';

  VodkaPage := CreateInputDirPage(LarpPage.ID, 'Select your Vodka folder',
    'Choose the folder that contains your Vodka installation.',
    'Select the folder containing vodka.exe and vodka-launcher.exe.', False, '');
  VodkaPage.Add('Vodka folder');
  VodkaPage.Values[0] := ExpandConstant('{param:VODKA|}');
  if VodkaPage.Values[0] = '' then
    VodkaPage.Values[0] := GetPreviousData('VodkaFolder', '');
  LauncherPage.Values[1] := VodkaPage.Values[0] <> '';

  LmbPage := CreateInputDirPage(VodkaPage.ID, 'Select your LarpMoreBetter folder',
    'Choose the folder that contains your LarpMoreBetter installation.',
    'Select the folder containing larp-launcher.exe.', False, '');
  LmbPage.Add('LarpMoreBetter folder');
  LmbPage.Values[0] := ExpandConstant('{param:LMB|}');
  if LmbPage.Values[0] = '' then
    LmbPage.Values[0] := GetPreviousData('LmbFolder', '');
  LauncherPage.Values[2] := LmbPage.Values[0] <> '';

  TequilaPage := CreateInputDirPage(LmbPage.ID, 'Select your Tequila folder',
    'Choose the folder that contains your Tequila installation.',
    'Select the folder containing tequila.exe and tequila-launcher.exe.', False, '');
  TequilaPage.Add('Tequila folder');
  TequilaPage.Values[0] := ExpandConstant('{param:TEQUILA|}');
  if TequilaPage.Values[0] = '' then
    TequilaPage.Values[0] := GetPreviousData('TequilaFolder', '');
  LauncherPage.Values[3] := TequilaPage.Values[0] <> '';
end;

function ShouldSkipPage(PageID: Integer): Boolean;
begin
  Result := ((PageID = LarpPage.ID) and not LauncherPage.Values[0]) or
    ((PageID = VodkaPage.ID) and not LauncherPage.Values[1]) or
    ((PageID = LmbPage.ID) and not LauncherPage.Values[2]) or
    ((PageID = TequilaPage.ID) and not LauncherPage.Values[3]);
end;

function NextButtonClick(CurPageID: Integer): Boolean;
begin
  Result := (CurPageID <> LauncherPage.ID) or LauncherPage.Values[0] or
    LauncherPage.Values[1] or LauncherPage.Values[2] or LauncherPage.Values[3];
  if not Result then
    SuppressibleMsgBox('Choose at least one launcher.', mbError, MB_OK, IDOK);
end;

function UpdateReadyMemo(Space, NewLine, MemoUserInfoInfo, MemoDirInfo, MemoTypeInfo,
  MemoComponentsInfo, MemoGroupInfo, MemoTasksInfo: String): String;
begin
  Result := '';
  if LauncherPage.Values[0] then
    Result := 'Larp folder' + NewLine + Space + LarpPage.Values[0];
  if LauncherPage.Values[1] then begin
    if Result <> '' then
      Result := Result + NewLine + NewLine;
    Result := Result + 'Vodka folder' + NewLine + Space + VodkaPage.Values[0];
  end;
  if LauncherPage.Values[2] then begin
    if Result <> '' then
      Result := Result + NewLine + NewLine;
    Result := Result + 'LarpMoreBetter folder' + NewLine + Space + LmbPage.Values[0];
  end;
  if LauncherPage.Values[3] then begin
    if Result <> '' then
      Result := Result + NewLine + NewLine;
    Result := Result + 'Tequila folder' + NewLine + Space + TequilaPage.Values[0];
  end;
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  if LauncherPage.Values[0] and (Trim(LarpPage.Values[0]) = '') then begin
    Result := 'Select the Larp folder containing series-x.cmd and series-s.cmd.';
    Exit;
  end;
  if LauncherPage.Values[1] and (Trim(VodkaPage.Values[0]) = '') then begin
    Result := 'Select the Vodka folder containing vodka.exe and vodka-launcher.exe.';
    Exit;
  end;
  if LauncherPage.Values[2] and (Trim(LmbPage.Values[0]) = '') then begin
    Result := 'Select the LarpMoreBetter folder containing larp-launcher.exe.';
    Exit;
  end;
  if LauncherPage.Values[3] and (Trim(TequilaPage.Values[0]) = '') then begin
    Result := 'Select the Tequila folder containing tequila.exe and tequila-launcher.exe.';
    Exit;
  end;
  ExtractTemporaryFile('manage-hook.ps1');
  ExtractTemporaryFile('leonidacord.example.ini');
  ExtractTemporaryFile('leonidacord-doctor.exe');
  if LauncherPage.Values[0] then
    ExtractTemporaryFile('larp-user.ps1');
#ifdef BundleVise
  ExtractTemporaryFile('LeonidaCordVise.asi');
#endif
  if LauncherPage.Values[1] or LauncherPage.Values[2] or LauncherPage.Values[3] then
    ExtractTemporaryFile('LeonidaCordVodka.dll');
  Result := RunHookTool('Check', ExpandConstant('{tmp}'));
end;

procedure CurStepChanged(CurStep: TSetupStep);
begin
  if CurStep = ssPostInstall then begin
    try
      IntegrationError := RunHookTool('Apply', ExpandConstant('{tmp}'));
    except
      IntegrationError := GetExceptionMessage;
      Log(IntegrationError);
    end;
    if IntegrationError <> '' then
      SuppressibleMsgBox('Setup could not update the launcher integrations.' + #13#10#13#10 +
        IntegrationError, mbError, MB_OK, IDOK);
  end;
end;

procedure CurPageChanged(CurPageID: Integer);
begin
  if (CurPageID = wpFinished) and (IntegrationError <> '') then begin
    WizardForm.FinishedHeadingLabel.Caption := 'Launcher integration could not be updated';
    WizardForm.FinishedLabel.Caption := IntegrationError + #13#10#13#10 +
      'Resolve the error and rerun setup.';
  end else if CurPageID = wpFinished then begin
    WizardForm.FinishedLabel.Caption := WizardForm.FinishedLabel.Caption + #13#10#13#10 +
      'To customize your Discord card, edit leonidacord.ini in your selected launcher folder. ' +
      'Setup adds missing options and keeps your existing settings.';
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
  if LauncherPage.Values[0] then
    SetPreviousData(PreviousDataKey, 'LarpFolder', LarpPage.Values[0])
  else
    SetPreviousData(PreviousDataKey, 'LarpFolder', '');
  if LauncherPage.Values[1] then
    SetPreviousData(PreviousDataKey, 'VodkaFolder', VodkaPage.Values[0])
  else
    SetPreviousData(PreviousDataKey, 'VodkaFolder', '');
  if LauncherPage.Values[2] then
    SetPreviousData(PreviousDataKey, 'LmbFolder', LmbPage.Values[0])
  else
    SetPreviousData(PreviousDataKey, 'LmbFolder', '');
  if LauncherPage.Values[3] then
    SetPreviousData(PreviousDataKey, 'TequilaFolder', TequilaPage.Values[0])
  else
    SetPreviousData(PreviousDataKey, 'TequilaFolder', '');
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
    ErrorText := RunHookTool('Remove', ExpandConstant('{app}'));
    if ErrorText <> '' then
      RaiseException(ErrorText);
  end;
end;
