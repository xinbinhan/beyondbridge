; Beyond Bridge Windows Installer Script (Inno Setup 6 Unicode)

#ifndef MyRepoRoot
  #define MyRepoRoot "..\.."
#endif
#ifndef MyAppVersion
  #define MyAppVersion "0.1.0"
#endif
#ifndef MyAppVersionTag
  #define MyAppVersionTag "v0.1.0"
#endif
#ifndef MyWinVer
  #define MyWinVer MyAppVersion + ".0"
#endif
#ifndef MyArch
  #define MyArch "amd64"
#endif
#ifndef MyStageDir
  #define MyStageDir MyRepoRoot + "\build\stage\windows-" + MyArch
#endif

[Setup]
AppId={{6F5A2E4C-9E3B-4B4A-9A91-2B7F8D6A4C10}
AppName=BB远控
AppVersion={#MyAppVersion}
AppVerName=BB远控 {#MyAppVersionTag}
AppPublisher=Beyond Bridge
DefaultDirName={code:GetDefaultInstallDir}
DirExistsWarning=no
DefaultGroupName=BB远控
UsePreviousGroup=no
AllowNoIcons=yes
DisableProgramGroupPage=yes
PrivilegesRequired=admin
UsedUserAreasWarning=no
#if MyArch == "arm64"
ArchitecturesAllowed=arm64
ArchitecturesInstallIn64BitMode=arm64
#else
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
#endif
SetupIconFile={#MyRepoRoot}\tools\beyondbridge\assets\beyondbridge.ico
UninstallDisplayIcon={app}\beyondbridge.exe
UninstallDisplayName=BB远控 {#MyAppVersionTag}
OutputDir={#MyRepoRoot}\dist
OutputBaseFilename=beyondbridge-{#MyAppVersionTag}-windows-{#MyArch}-setup
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
VersionInfoVersion={#MyWinVer}
VersionInfoCompany=Beyond Bridge
VersionInfoProductName=BB远控
VersionInfoDescription=BB远控安装程序
CloseApplications=force
CloseApplicationsFilter=beyondbridge.exe,beyondbridge-viewer.exe,beyondbridge-streamer.exe,ldq-remote.exe,ldq-remote-viewer.exe,ldq-remote-streamer.exe
RestartApplications=no

[Languages]
Name: "chinesesimplified"; MessagesFile: "compiler:Default.isl,{#MyRepoRoot}\tools\installer\ChineseSimplified.isl"

[Messages]
BeveledLabel=BB远控 {#MyAppVersionTag}

[Tasks]
Name: "desktopicon"; Description: "创建桌面快捷方式"
Name: "autostart"; Description: "开机后自动运行"; Flags: unchecked

[Files]
Source: "{#MyRepoRoot}\LICENSE"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#MyRepoRoot}\THIRD_PARTY_NOTICES.md"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#MyStageDir}\beyondbridge.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#MyStageDir}\beyondbridge-service.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#MyStageDir}\beyondbridge-streamer.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "{#MyStageDir}\beyondbridge-viewer.exe"; DestDir: "{app}"; Flags: ignoreversion
#if MyArch == "amd64"
Source: "{#MyStageDir}\vdd\*"; DestDir: "{app}\vdd"; Flags: ignoreversion recursesubdirs createallsubdirs
#endif

[Icons]
Name: "{group}\BB远控"; Filename: "{app}\beyondbridge.exe"
Name: "{group}\卸载 BB远控"; Filename: "{uninstallexe}"
Name: "{autodesktop}\BB远控"; Filename: "{app}\beyondbridge.exe"; Tasks: desktopicon

[Registry]
Root: HKCU; Subkey: "SOFTWARE\Microsoft\Windows\CurrentVersion\Run"; ValueType: string; ValueName: "BeyondBridgeRemoteDesktop"; ValueData: """{app}\beyondbridge.exe"" -minimized"; Tasks: autostart; Flags: uninsdeletevalue

[InstallDelete]
Type: files; Name: "{app}\ldq-remote.exe"
Type: files; Name: "{app}\ldq-remote-service.exe"
Type: files; Name: "{app}\ldq-remote-streamer.exe"
Type: files; Name: "{app}\ldq-remote-viewer.exe"
Type: files; Name: "{autodesktop}\LDQ远程.lnk"
Type: files; Name: "{autoprograms}\LDQ远程\LDQ远程.lnk"
Type: files; Name: "{autoprograms}\LDQ远程\卸载 LDQ远程.lnk"

[Run]
Filename: "{app}\beyondbridge.exe"; Description: "打开 BB远控主界面"; Flags: nowait postinstall skipifsilent runasoriginaluser

[Code]
var
  WasServiceInstalled: Boolean;
  WasServiceRunning: Boolean;
  WasTrayRunning: Boolean;
  HadAutostartBefore: Boolean;
  VddNeedsRestart: Boolean;
  DetectedPortableDir: string;

function NeedRestart(): Boolean;
begin
  Result := VddNeedsRestart;
end;

function ExtractExePathFromCommandLine(const RawCmd: string): string;
var
  S, LowerS: string;
  QuoteEnd, ExePos, ScanPos: Integer;
  Ch: Char;
begin
  Result := '';
  S := Trim(RawCmd);
  if S = '' then
    Exit;

  if S[1] = '"' then
  begin
    Delete(S, 1, 1);
    QuoteEnd := Pos('"', S);
    if QuoteEnd > 1 then
      Result := Trim(Copy(S, 1, QuoteEnd - 1));
    Exit;
  end;

  LowerS := Lowercase(S);
  ScanPos := 1;
  while ScanPos <= Length(LowerS) do
  begin
    ExePos := Pos('.exe', Copy(LowerS, ScanPos, Length(LowerS) - ScanPos + 1));
    if ExePos = 0 then
      Break;
    ExePos := ScanPos + ExePos - 1;
    if ExePos + 3 = Length(S) then
    begin
      Result := S;
      Exit;
    end;
    Ch := S[ExePos + 4];
    if (Ch = ' ') or (Ch = #9) then
    begin
      Result := Trim(Copy(S, 1, ExePos + 3));
      Exit;
    end;
    ScanPos := ExePos + 4;
  end;
  Result := S;
end;

function TryDetectPortableDirFromService(const ServiceKeyName: string): string;
var
  RawImagePath, ExePath, DirPath: string;
begin
  Result := '';
  if not RegQueryStringValue(HKEY_LOCAL_MACHINE, 'SYSTEM\CurrentControlSet\Services\' + ServiceKeyName, 'ImagePath', RawImagePath) then
    Exit;
  ExePath := ExtractExePathFromCommandLine(RawImagePath);
  if ExePath = '' then
    Exit;
  DirPath := RemoveBackslashUnlessRoot(ExtractFileDir(ExePath));
  if (DirPath <> '') and DirExists(DirPath) then
  begin
    if FileExists(DirPath + '\beyondbridge-service.exe') or FileExists(DirPath + '\beyondbridge.exe') or FileExists(DirPath + '\beyondbridge-tunnel.exe') then
      Result := DirPath;
  end;
end;

function TryDetectPortableDirFromAutostart: string;
var
  RawCmd, ExePath, DirPath: string;
begin
  Result := '';
  if not RegQueryStringValue(HKEY_CURRENT_USER, 'SOFTWARE\Microsoft\Windows\CurrentVersion\Run', 'BeyondBridgeRemoteDesktop', RawCmd) then
    Exit;
  ExePath := ExtractExePathFromCommandLine(RawCmd);
  if ExePath = '' then
    Exit;
  DirPath := RemoveBackslashUnlessRoot(ExtractFileDir(ExePath));
  if (DirPath <> '') and DirExists(DirPath) and FileExists(DirPath + '\beyondbridge.exe') then
    Result := DirPath;
end;

function GetDefaultInstallDir(Param: string): string;
var
  Cand: string;
begin
  if DetectedPortableDir = '' then
  begin
    Cand := TryDetectPortableDirFromService('BeyondBridgeRemoteService');
    if Cand = '' then
      Cand := TryDetectPortableDirFromService('BeyondBridgeTunnelService');
    if Cand = '' then
      Cand := TryDetectPortableDirFromAutostart;
    DetectedPortableDir := Cand;
  end;

  if DetectedPortableDir <> '' then
    Result := DetectedPortableDir
  else
    Result := ExpandConstant('{autopf}\Beyond Bridge');
end;

function IsProcessRunning(const ExeName: string): Boolean;
var
  Rc: Integer;
begin
  Result := Exec('cmd.exe', '/c tasklist /FI "IMAGENAME eq ' + ExeName + '" /NH | find /I "' + ExeName + '"', '', SW_HIDE, ewWaitUntilTerminated, Rc) and (Rc = 0);
end;

function IsServiceActive(const SvcName: string): Boolean;
var
  Rc: Integer;
begin
  Result := Exec('cmd.exe', '/c sc query ' + SvcName + ' | findstr /C:"RUNNING" /C:"START_PENDING" /C:"STOP_PENDING"', '', SW_HIDE, ewWaitUntilTerminated, Rc) and (Rc = 0);
end;

procedure StopServiceBestEffort(const SvcName: string);
var
  Rc, Tries: Integer;
begin
  Exec('sc.exe', 'stop ' + SvcName, '', SW_HIDE, ewWaitUntilTerminated, Rc);
  for Tries := 1 to 40 do
  begin
    if not IsServiceActive(SvcName) then
      Break;
    Sleep(500);
  end;
  Sleep(400);
end;

procedure KillDesktopAndChildProcesses;
var
  Rc: Integer;
begin
  Exec('taskkill.exe', '/F /IM ldq-remote.exe /T', '', SW_HIDE, ewWaitUntilTerminated, Rc);
  Exec('taskkill.exe', '/F /IM ldq-remote-viewer.exe /T', '', SW_HIDE, ewWaitUntilTerminated, Rc);
  Exec('taskkill.exe', '/F /IM ldq-remote-streamer.exe /T', '', SW_HIDE, ewWaitUntilTerminated, Rc);
  Exec('taskkill.exe', '/F /IM ldq-remote-service.exe /T', '', SW_HIDE, ewWaitUntilTerminated, Rc);
  Exec('taskkill.exe', '/F /IM beyondbridge.exe /T', '', SW_HIDE, ewWaitUntilTerminated, Rc);
  Exec('taskkill.exe', '/F /IM beyondbridge-viewer.exe /T', '', SW_HIDE, ewWaitUntilTerminated, Rc);
  Exec('taskkill.exe', '/F /IM beyondbridge-streamer.exe /T', '', SW_HIDE, ewWaitUntilTerminated, Rc);
  if (not IsServiceActive('BeyondBridgeRemoteService')) and IsProcessRunning('beyondbridge-service.exe') then
    Exec('taskkill.exe', '/F /IM beyondbridge-service.exe /T', '', SW_HIDE, ewWaitUntilTerminated, Rc);
  Sleep(300);
end;

function LaunchDesktopClient(const Params: string): Boolean;
var
  Rc: Integer;
  SvcExe, LaunchArgs, AppDir: string;
begin
  SvcExe := ExpandConstant('{app}\beyondbridge-service.exe');
  AppDir := ExpandConstant('{app}');
  if Trim(Params) <> '' then
    LaunchArgs := 'desktop-launch ' + Params
  else
    LaunchArgs := 'desktop-launch';
  Result := ExecAsOriginalUser(SvcExe, LaunchArgs, AppDir, SW_HIDE, ewWaitUntilTerminated, Rc) and (Rc = 0);
  if not Result then
    Result := Exec(SvcExe, LaunchArgs, AppDir, SW_HIDE, ewWaitUntilTerminated, Rc) and (Rc = 0);
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
var
  Rc: Integer;
  OldRunVal, OldSvcExe: string;
begin
  WasServiceInstalled := False;
  WasServiceRunning := False;
  WasTrayRunning := IsProcessRunning('beyondbridge.exe');
  HadAutostartBefore := RegQueryStringValue(HKEY_CURRENT_USER, 'SOFTWARE\Microsoft\Windows\CurrentVersion\Run', 'BeyondBridgeRemoteDesktop', OldRunVal) and (Trim(OldRunVal) <> '');
  if not HadAutostartBefore then
    HadAutostartBefore := RegQueryStringValue(HKEY_CURRENT_USER, 'SOFTWARE\Microsoft\Windows\CurrentVersion\Run', 'LdqRemoteDesktop', OldRunVal) and (Trim(OldRunVal) <> '');
  RegDeleteValue(HKEY_CURRENT_USER, 'SOFTWARE\Microsoft\Windows\CurrentVersion\Run', 'LdqRemoteDesktop');
  if not RegKeyExists(HKEY_CURRENT_USER, 'Software\BEYONDBRIDGERemote') then
    Exec('reg.exe', 'copy HKCU\Software\LDQRemote HKCU\Software\BEYONDBRIDGERemote /s /f', '', SW_HIDE, ewWaitUntilTerminated, Rc);
  VddNeedsRestart := False;

  if Exec('sc.exe', 'query LdqRemoteService', '', SW_HIDE, ewWaitUntilTerminated, Rc) and (Rc = 0) then
  begin
    WasServiceInstalled := True;
    if IsServiceActive('LdqRemoteService') then WasServiceRunning := True;
    StopServiceBestEffort('LdqRemoteService');
  end;
  if Exec('sc.exe', 'query LdqTunnelService', '', SW_HIDE, ewWaitUntilTerminated, Rc) and (Rc = 0) then
  begin
    WasServiceInstalled := True;
    if IsServiceActive('LdqTunnelService') then WasServiceRunning := True;
    StopServiceBestEffort('LdqTunnelService');
  end;

  OldSvcExe := ExpandConstant('{app}\beyondbridge-service.exe');
  if FileExists(OldSvcExe) and (IsServiceActive('BeyondBridgeRemoteService') or IsProcessRunning('beyondbridge-service.exe')) then
    Exec(OldSvcExe, 'service notify-updating', '', SW_HIDE, ewWaitUntilTerminated, Rc);

  if Exec('sc.exe', 'query BeyondBridgeRemoteService', '', SW_HIDE, ewWaitUntilTerminated, Rc) and (Rc = 0) then
  begin
    WasServiceInstalled := True;
    if IsServiceActive('BeyondBridgeRemoteService') then
      WasServiceRunning := True;
    StopServiceBestEffort('BeyondBridgeRemoteService');
  end;

  if Exec('sc.exe', 'query BeyondBridgeTunnelService', '', SW_HIDE, ewWaitUntilTerminated, Rc) and (Rc = 0) then
  begin
    if not WasServiceInstalled then
      WasServiceInstalled := True;
    if IsServiceActive('BeyondBridgeTunnelService') then
      WasServiceRunning := True;
    StopServiceBestEffort('BeyondBridgeTunnelService');
  end;

  KillDesktopAndChildProcesses;
  Result := '';
end;

function IsLaunchGuiChecked: Boolean;
var
  I: Integer;
begin
  Result := False;
  if WizardForm = nil then
    Exit;
  if WizardForm.RunList = nil then
    Exit;
  for I := 0 to WizardForm.RunList.Items.Count - 1 do
  begin
    if WizardForm.RunList.Checked[I] then
    begin
      Result := True;
      Exit;
    end;
  end;
end;

procedure CurStepChanged(CurStep: TSetupStep);
var
  Rc: Integer;
  SyncArgs, RunVal: string;
begin
  if CurStep = ssPostInstall then
  begin
    if not Exec(ExpandConstant('{app}\beyondbridge-service.exe'), 'vdd install -if-missing', '', SW_HIDE, ewWaitUntilTerminated, Rc) then
    begin
      if not WizardSilent then
        MsgBox('主程序已安装完成，但未能自动启动虚拟显示器驱动安装。' #13#10 '您稍后可在「BB远控 -> 高级设置」中点击「安装 / 修复驱动」完成安装。', mbInformation, MB_OK);
    end
    else if Rc = 3010 then
    begin
      VddNeedsRestart := True;
    end
    else if Rc <> 0 then
    begin
      if not WizardSilent then
      begin
        #if MyArch == "arm64"
        MsgBox('主程序已安装完成，但虚拟显示器驱动未能自动安装（错误码 ' + IntToStr(Rc) + '，Windows ARM64 需开启测试模式或禁用驱动强制签名）。' #13#10 '您稍后可在「BB远控 -> 高级设置」中点击「安装 / 修复驱动」按向导完成授权。', mbInformation, MB_OK);
        #else
        MsgBox('主程序已安装完成，但虚拟显示器驱动未能自动安装（错误码 ' + IntToStr(Rc) + '）。' #13#10 '若此前刚卸载过旧版驱动或正在等待系统更新，请先重启一次电脑，再打开「BB远控 -> 高级设置」点击「安装 / 修复驱动」。', mbInformation, MB_OK);
        #endif
      end;
    end;

    if HadAutostartBefore and (not WizardIsTaskSelected('autostart')) then
    begin
      RunVal := '"' + ExpandConstant('{app}\beyondbridge.exe') + '" -minimized';
      RegWriteStringValue(HKEY_CURRENT_USER, 'SOFTWARE\Microsoft\Windows\CurrentVersion\Run', 'BeyondBridgeRemoteDesktop', RunVal);
    end;

    if WasServiceInstalled then
    begin
      if WasServiceRunning then
        SyncArgs := 'service sync-installed -start=true'
      else
        SyncArgs := 'service sync-installed -start=false';
      if (not Exec(ExpandConstant('{app}\beyondbridge-service.exe'), SyncArgs, '', SW_HIDE, ewWaitUntilTerminated, Rc)) or (Rc <> 0) then
      begin
        if not WizardSilent then
          MsgBox('后台服务配置同步或启动未完成（错误码 ' + IntToStr(Rc) + '），请在打开 BB远控 后点击「启动服务」。', mbError, MB_OK);
      end;
    end;

    if WizardSilent then
      LaunchDesktopClient('-minimized');
  end
  else if CurStep = ssDone then
  begin
    if (not WizardSilent) and (not VddNeedsRestart) and WasTrayRunning and (not IsLaunchGuiChecked) and (not IsProcessRunning('beyondbridge.exe')) then
      LaunchDesktopClient('-minimized');
  end;
end;

function ExtractStateDirFromServiceImagePath(const RawCmd: string): string;
var
  LowerS, Rest: string;
  FlagPos, QuotePos, SpacePos: Integer;
begin
  Result := '';
  LowerS := Lowercase(RawCmd);
  FlagPos := Pos('-state-dir=', LowerS);
  if FlagPos = 0 then
    Exit;
  Rest := Trim(Copy(RawCmd, FlagPos + Length('-state-dir='), Length(RawCmd) - FlagPos - Length('-state-dir=') + 1));
  if Rest = '' then
    Exit;
  if Rest[1] = '"' then
  begin
    Delete(Rest, 1, 1);
    QuotePos := Pos('"', Rest);
    if QuotePos > 1 then
      Result := Trim(Copy(Rest, 1, QuotePos - 1));
    Exit;
  end;
  SpacePos := Pos(' ', Rest);
  if SpacePos > 0 then
    Result := Trim(Copy(Rest, 1, SpacePos - 1))
  else
    Result := Rest;
end;

function TryDetectServiceStateDir(const ServiceKeyName: string): string;
var
  RawImagePath: string;
begin
  Result := '';
  if RegQueryStringValue(HKEY_LOCAL_MACHINE, 'SYSTEM\CurrentControlSet\Services\' + ServiceKeyName, 'ImagePath', RawImagePath) then
    Result := ExtractStateDirFromServiceImagePath(RawImagePath);
end;

function IsSafeBeyondBridgeDataDir(const DirPath: string): Boolean;
var
  Clean, LowerName: string;
begin
  Result := False;
  Clean := RemoveBackslashUnlessRoot(Trim(DirPath));
  if (Length(Clean) < 8) or (not DirExists(Clean)) then
    Exit;
  LowerName := Lowercase(ExtractFileName(Clean));
  Result := (LowerName = 'beyondbridge') or (LowerName = 'beyondbridge-tunnel') or
            (LowerName = 'beyondbridge.exe') or (LowerName = 'beyondbridge-tunnel.exe');
end;

procedure TryDeleteBeyondBridgeDataDir(const DirPath: string);
var
  Clean: string;
begin
  Clean := RemoveBackslashUnlessRoot(Trim(DirPath));
  if IsSafeBeyondBridgeDataDir(Clean) then
    DelTree(Clean, True, True, True);
end;

procedure TryDeleteStateDirAndSiblings(const StateDir: string);
var
  Clean, ParentDir: string;
begin
  Clean := RemoveBackslashUnlessRoot(Trim(StateDir));
  if Clean = '' then
    Exit;
  TryDeleteBeyondBridgeDataDir(Clean);
  ParentDir := RemoveBackslashUnlessRoot(ExtractFileDir(Clean));
  if (ParentDir <> '') and (Length(ParentDir) >= 3) then
  begin
    TryDeleteBeyondBridgeDataDir(ParentDir + '\beyondbridge');
    TryDeleteBeyondBridgeDataDir(ParentDir + '\beyondbridge-tunnel');
    TryDeleteBeyondBridgeDataDir(ParentDir + '\beyondbridge.exe');
    TryDeleteBeyondBridgeDataDir(ParentDir + '\beyondbridge-tunnel.exe');
  end;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  Rc: Integer;
  SvcStateDir1, SvcStateDir2: string;
begin
  if CurUninstallStep = usUninstall then
  begin
    SvcStateDir1 := TryDetectServiceStateDir('BeyondBridgeRemoteService');
    SvcStateDir2 := TryDetectServiceStateDir('BeyondBridgeTunnelService');

    Exec(ExpandConstant('{app}\beyondbridge-service.exe'), 'service uninstall', '', SW_HIDE, ewWaitUntilTerminated, Rc);
    KillDesktopAndChildProcesses;
    RegDeleteValue(HKEY_CURRENT_USER, 'SOFTWARE\Microsoft\Windows\CurrentVersion\Run', 'BeyondBridgeRemoteDesktop');

    if not UninstallSilent then
    begin
      if MsgBox('是否同时清除已保存的配对设备、安全证书、连接配置与日志？' #13#10 '选择"否"可在下次重装后免扫码直接连接。', mbConfirmation, MB_YESNO or MB_DEFBUTTON2) = IDYES then
      begin
        TryDeleteStateDirAndSiblings(SvcStateDir1);
        TryDeleteStateDirAndSiblings(SvcStateDir2);
        TryDeleteStateDirAndSiblings(ExpandConstant('{commonappdata}\beyondbridge'));
        TryDeleteStateDirAndSiblings(ExpandConstant('{userappdata}\beyondbridge'));
        TryDeleteStateDirAndSiblings(ExpandConstant('{localappdata}\beyondbridge'));
      end;

      if MsgBox('是否同时卸载虚拟显示器驱动（VDD）？' #13#10 '若暂无其他工具使用它，可选择"是"一并移除。', mbConfirmation, MB_YESNO or MB_DEFBUTTON2) = IDYES then
        Exec(ExpandConstant('{app}\beyondbridge-service.exe'), 'vdd uninstall', '', SW_HIDE, ewWaitUntilTerminated, Rc);
    end;
  end;
end;
