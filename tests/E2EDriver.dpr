program E2EDriver;

{$APPTYPE CONSOLE}

uses
  Windows, SysUtils, Classes, IniFiles,
  WakaTimeCLIInstaller in '..\src\WakaTimeCLIInstaller.pas',
  WakaTimeCommandBuilder in '..\src\WakaTimeCommandBuilder.pas',
  WakaTimeHeartbeatSender in '..\src\WakaTimeHeartbeatSender.pas',
  WakaTimeLogger in '..\src\WakaTimeLogger.pas',
  WakaTimeSendHeartbeatThread in '..\src\WakaTimeSendHeartbeatThread.pas',
  WakaTimeTodayStats in '..\src\WakaTimeTodayStats.pas',
  WakaTimeSettings in '..\src\WakaTimeSettings.pas';

procedure Fail(const Msg: string);
begin
  WriteLn('E2E FAIL: ' + Msg);
  ExitCode := 1;
end;

var
  HomeDir, CliDir, ApiUrl, SourceFile, CppFile, CliExe: string;
  Installer: TWakaTimeCLIInstaller;
  Ini: TIniFile;
  Sender: TWakaTimeHeartbeatSender;
  TodayThread: TWakaTimeTodayThread;
  StartTick: Cardinal;
begin
  try
    if ParamCount < 2 then
    begin
      Fail('Usage: E2EDriver.exe <WAKATIME_HOME> <ApiUrl>');
      Exit;
    end;

    HomeDir := ParamStr(1);
    ApiUrl := ParamStr(2);
    SetEnvironmentVariable('WAKATIME_HOME', PChar(HomeDir));
    SetCurrentDir(HomeDir);
    CliDir := HomeDir + '\.wakatime';
    ForceDirectories(CliDir);

    // 1. Install real wakatime-cli from GitHub releases
    WriteLn('[E2E] Installing wakatime-cli into ' + CliDir);
    Installer := TWakaTimeCLIInstaller.Create(CliDir);
    try
      Installer.Install;
    finally
      Installer.Free;
    end;

    CliExe := CliDir + '\wakatime-cli.exe';
    if not FileExists(CliExe) then
    begin
      Fail('wakatime-cli.exe was not installed');
      Exit;
    end;

    // 2. Configure API key and point CLI to the local mock HTTP server
    Ini := TIniFile.Create(HomeDir + '\.wakatime.cfg');
    try
      Ini.WriteString('settings', 'api_key', 'a1b2c3d4-e5f6-4a7b-8c9d-0e1f2a3b4c5d');
      Ini.WriteString('settings', 'api_url', ApiUrl);
      Ini.WriteString('settings', 'offline', 'false');
      Ini.WriteString('settings', 'sync_ai_disabled', 'true');
      Ini.WriteString('settings', 'heartbeat_rate_limit_seconds', '0');
      Ini.WriteString('settings', 'debug', 'true');
    finally
      Ini.Free;
    end;
    WakaSettings.Load;
    WakaSettings.Debug := True;

    SourceFile := HomeDir + '\My Project=v1\Unit1.pas';
    ForceDirectories(ExtractFileDir(SourceFile));
    with TStringList.Create do
    try
      Text := 'unit Unit1;' + sLineBreak + 'interface' + sLineBreak + 'implementation' + sLineBreak + 'end.';
      SaveToFile(SourceFile);
    finally
      Free;
    end;

    CppFile := HomeDir + '\My Project=v1\Main.cpp';
    with TStringList.Create do
    try
      Text := 'int main() { return 0; }';
      SaveToFile(CppFile);
    finally
      Free;
    end;

    // 3. Send heartbeats through the plugin's real heartbeat sender + CLI thread
    Sender := TWakaTimeHeartbeatSender.Create;
    try
      WriteLn('[E2E] Sending Delphi heartbeat (isWrite=false)');
      Sender.SendHeartbeat(SourceFile, 'My Project=v1.dproj', 42, False, 'delphi');
      Sleep(2500); // allow CLI background process to flush

      WriteLn('[E2E] Sending C++Builder write heartbeat (isWrite=true)');
      Sender.SendHeartbeat(CppFile, 'My Project=v1.cbproj', 10, True, 'cppbuilder');
      Sleep(2500);

      WriteLn('[E2E] Sending build heartbeat (category=building, lineno=15, cursorpos=8)');
      Sender.SendHeartbeat(SourceFile, 'My Project=v1.dproj', 42, False, 'delphi', waBuilding, 15, 8);

      // 4. Query --today stats via TWakaTimeTodayThread
      WriteLn('[E2E] Querying today stats (--today)');
      TodayThread := TWakaTimeTodayThread.Create(CliDir);
      TodayThread.WaitFor;
      try
        if TodayThread.ResultText <> '1 hr 23 mins' then
        begin
          Fail('Unexpected today stats: ' + TodayThread.ResultText);
          Exit;
        end;
        WriteLn('[E2E] Today stats parsed OK: ' + TodayThread.ResultText);
      finally
        TodayThread.Free;
      end;

      StartTick := GetTickCount;
      repeat
        Sleep(200);
      until (GetTickCount - StartTick > 12000);
    finally
      Sender.Free;
    end;

    WriteLn('E2E DRIVER OK');
  except
    on E: Exception do
      Fail(E.ClassName + ': ' + E.Message);
  end;
end.
