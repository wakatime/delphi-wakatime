unit WakaTimeCLIInstaller;

interface

uses
  Classes, Windows, SysUtils, WakaTimeLogger;

type
  TWakaTimeCLIInstaller = class
  private
    FCLIPath: string;
    function GetOsArchitecture: string;
    function GetCLIDownloadURL: string;
    procedure DownloadFile(const AUrl, AOutputFile: string);
    function IsCliLatest: Boolean;
    function IsUpdateCheckDue: Boolean;
    procedure RecordUpdateCheck;
    procedure BackupCLI;
    procedure RestoreCLI;
    procedure RemoveCLIBackup;
    procedure MoveExtractedFiles(const ASourceDir, ADestDir: string);
  public
    constructor Create(const CLIPath: string);
    procedure Install;
    procedure UnzipFile(const AZipFile, AOutputDir: string);
    function RunAndWait(const ACmd: string): string;
    property CLIPath: string read FCLIPath;
  end;

function DetectWindowsArchitecture: string;

implementation

uses
  IniFiles, ShellApi, DateUtils;

{$I DelphiVersions.inc}

const
  UpdateCheckIntervalSeconds = 4 * 60 * 60; // 4 hours, matching official plugins

function DetectWindowsArchitecture: string;
type
  TIsWow64ProcessFunc = function(hProcess: THandle; out Wow64Process: BOOL): BOOL; stdcall;
var
  KernelHandle: THandle;
  IsWow64Proc: TIsWow64ProcessFunc;
  IsWow64: BOOL;
  ArchEnv: string;
begin
  Result := '386';

  KernelHandle := GetModuleHandle('kernel32.dll');
  if KernelHandle <> 0 then
  begin
    IsWow64Proc := GetProcAddress(KernelHandle, 'IsWow64Process');
    if Assigned(IsWow64Proc) then
    begin
      IsWow64 := False;
      if IsWow64Proc(GetCurrentProcess, IsWow64) and IsWow64 then
      begin
        Result := 'amd64';
        Exit;
      end;
    end;
  end;

  ArchEnv := GetEnvironmentVariable('PROCESSOR_ARCHITEW6432');
  if ArchEnv = '' then
    ArchEnv := GetEnvironmentVariable('PROCESSOR_ARCHITECTURE');

  if SameText(ArchEnv, 'AMD64') then
    Result := 'amd64'
  else if SameText(ArchEnv, 'ARM64') then
    Result := 'arm64';
end;

constructor TWakaTimeCLIInstaller.Create(const CLIPath: string);
begin
  inherited Create;
  FCLIPath := IncludeTrailingPathDelimiter(CLIPath);

  if not DirectoryExists(FCLIPath) then
    ForceDirectories(FCLIPath);
end;

function TWakaTimeCLIInstaller.GetOsArchitecture: string;
begin
  Result := DetectWindowsArchitecture;
end;

procedure TWakaTimeCLIInstaller.BackupCLI;
var
  CLIFile, BackupFile: string;
begin
  CLIFile := FCLIPath + 'wakatime-cli.exe';
  BackupFile := FCLIPath + 'wakatime-cli.exe.backup';
  if FileExists(BackupFile) then
    DeleteFile(BackupFile);
  if FileExists(CLIFile) then
    RenameFile(CLIFile, BackupFile);
end;

procedure TWakaTimeCLIInstaller.RestoreCLI;
var
  CLIFile, BackupFile: string;
begin
  CLIFile := FCLIPath + 'wakatime-cli.exe';
  BackupFile := FCLIPath + 'wakatime-cli.exe.backup';
  if FileExists(CLIFile) then
    DeleteFile(CLIFile);
  if FileExists(BackupFile) then
    RenameFile(BackupFile, CLIFile);
end;

procedure TWakaTimeCLIInstaller.RemoveCLIBackup;
var
  BackupFile: string;
begin
  BackupFile := FCLIPath + 'wakatime-cli.exe.backup';
  if FileExists(BackupFile) then
    DeleteFile(BackupFile);
end;

procedure TWakaTimeCLIInstaller.MoveExtractedFiles(const ASourceDir, ADestDir: string);
var
  SearchRec: TSearchRec;
  SrcFile, DstFile: string;
begin
  if FindFirst(IncludeTrailingPathDelimiter(ASourceDir) + '*.*', faAnyFile, SearchRec) = 0 then
  try
    repeat
      if (SearchRec.Name <> '.') and (SearchRec.Name <> '..') and ((SearchRec.Attr and faDirectory) = 0) then
      begin
        SrcFile := IncludeTrailingPathDelimiter(ASourceDir) + SearchRec.Name;
        DstFile := IncludeTrailingPathDelimiter(ADestDir) + SearchRec.Name;
        if not MoveFileEx(PChar(SrcFile), PChar(DstFile), MOVEFILE_REPLACE_EXISTING or MOVEFILE_WRITE_THROUGH) then
          raise Exception.CreateFmt('Failed to replace %s (error %d)', [DstFile, GetLastError]);
      end;
    until FindNext(SearchRec) <> 0;
  finally
    FindClose(SearchRec);
  end;
end;

procedure TWakaTimeCLIInstaller.UnzipFile(const AZipFile, AOutputDir: string);
var
  PowerShellCmd, TempDir, ExtractedCLI, TargetCLI: string;
begin
  TWakaTimeLogger.LogInstall('Unziping wakatime');
  TempDir := IncludeTrailingPathDelimiter(AOutputDir) + 'extract-tmp';
  if DirectoryExists(TempDir) then
    RemoveDir(TempDir);

  PowerShellCmd := 'powershell.exe -noprofile -command "& { Add-Type -A ''System.IO.Compression.FileSystem''; ' +
    '[IO.Compression.ZipFile]::ExtractToDirectory(''' + AZipFile + ''', ''' + TempDir + ''') }"';
  RunAndWait(PowerShellCmd);

  if FileExists(TempDir + '\wakatime-cli-windows-' + GetOsArchitecture + '.exe') or
     FileExists(TempDir + '\wakatime-cli.exe') then
  begin
    BackupCLI;
    try
      MoveExtractedFiles(TempDir, AOutputDir);

      ExtractedCLI := IncludeTrailingPathDelimiter(AOutputDir) + 'wakatime-cli-windows-' + GetOsArchitecture + '.exe';
      TargetCLI := IncludeTrailingPathDelimiter(AOutputDir) + 'wakatime-cli.exe';
      if FileExists(ExtractedCLI) then
        if not MoveFileEx(PChar(ExtractedCLI), PChar(TargetCLI), MOVEFILE_REPLACE_EXISTING or MOVEFILE_WRITE_THROUGH) then
          raise Exception.CreateFmt('Failed to rename CLI executable (error %d)', [GetLastError]);

      if not FileExists(TargetCLI) then
        raise Exception.Create('wakatime-cli executable not found after extraction');

      RemoveCLIBackup;
    except
      RestoreCLI;
      raise;
    end;
  end;

  if FileExists(AZipFile) then
    DeleteFile(AZipFile);
  if DirectoryExists(TempDir) then
    RemoveDir(TempDir);
  TWakaTimeLogger.LogInstall('Unziping wakatime finished');
end;

procedure TWakaTimeCLIInstaller.Install;
var
  ZipFile: string;
begin
  TWakaTimeLogger.LogInstall('Install starting');

  ZipFile := FCLIPath + 'wakatime-cli.zip';

  if not IsCliLatest then
  begin
    DownloadFile(GetCLIDownloadURL, ZipFile);
    if FileExists(ZipFile) then
    begin
      UnzipFile(ZipFile, FCLIPath);
      RecordUpdateCheck;
    end;
  end;

  TWakaTimeLogger.LogInstall('Install ended');
end;

function TWakaTimeCLIInstaller.IsUpdateCheckDue: Boolean;
var
  IniFile: TIniFile;
  LastCheck: Int64;
begin
  IniFile := TIniFile.Create(FCLIPath + 'wakatime-internal.cfg');
  try
    LastCheck := StrToInt64Def(IniFile.ReadString('internal', 'cli_version_last_accessed', '0'), 0);
    Result := (Now - UnixToDateTime(LastCheck)) * 86400 > UpdateCheckIntervalSeconds;
  finally
    IniFile.Free;
  end;
end;

procedure TWakaTimeCLIInstaller.RecordUpdateCheck;
var
  IniFile: TIniFile;
begin
  IniFile := TIniFile.Create(FCLIPath + 'wakatime-internal.cfg');
  try
    IniFile.WriteString('internal', 'cli_version_last_accessed', IntToStr(DateTimeToUnix(Now)));
  finally
    IniFile.Free;
  end;
end;

function TWakaTimeCLIInstaller.IsCliLatest: Boolean;
var
  PowerShellCmd, WakaTimeCLI, InstalledVersion, LatestVersion: string;
begin
  TWakaTimeLogger.LogInstall('Checking wakatime version');

  WakaTimeCLI := FCLIPath + 'wakatime-cli.exe';

  TWakaTimeLogger.LogInstall('WakaTimeCLI: ' + WakaTimeCLI);

  if not FileExists(WakaTimeCLI) then
  begin
    TWakaTimeLogger.LogInstall('Checking wakatime version finished, no cli installed yet');
    Result := False;
    Exit;
  end;

  if not IsUpdateCheckDue then
  begin
    TWakaTimeLogger.LogInstall('Skipping CLI update check (checked recently)');
    Result := True;
    Exit;
  end;

  // Get installed version
  PowerShellCmd := Format('powershell.exe -noprofile -command "& { %swakatime-cli --version }"', [FCLIPath]);
  InstalledVersion := RunAndWait(PowerShellCmd);

  // Get latest version
  PowerShellCmd := 'powershell.exe -noprofile -command "& { ' +
    '(Invoke-WebRequest -UseBasicParsing -Uri https://api.github.com/repos/wakatime/wakatime-cli/releases/latest ' +
    '-Headers @{ ''User-Agent'' = ''delphi-wakatime'' }).Content | ConvertFrom-Json | Select-Object -ExpandProperty tag_name }"';
  LatestVersion := RunAndWait(PowerShellCmd);

  RecordUpdateCheck;

  if LatestVersion = '' then
  begin
    TWakaTimeLogger.LogInstall('Failed to get latest version.');
    Result := True;
    Exit;
  end;

  Result := SameText(InstalledVersion, LatestVersion);

  TWakaTimeLogger.LogInstall('Checking wakatime version finished');
end;

function TWakaTimeCLIInstaller.GetCLIDownloadURL: string;
begin
  Result := Format('https://github.com/wakatime/wakatime-cli/releases/latest/download/wakatime-cli-windows-%s.zip',
    [GetOsArchitecture]);
end;

procedure TWakaTimeCLIInstaller.DownloadFile(const AUrl, AOutputFile: string);
var
  PowerShellCmd: string;
begin
  TWakaTimeLogger.LogInstall('Downloading wakatime');
  if FileExists(AOutputFile) then
    DeleteFile(AOutputFile);
  PowerShellCmd := 'powershell.exe -noprofile -command "& { Invoke-WebRequest -UseBasicParsing -Uri ''' +
    AUrl + ''' -OutFile ''' + AOutputFile + ''' }"';
  RunAndWait(PowerShellCmd);
  TWakaTimeLogger.LogInstall('Downloading wakatime finished');
end;

{$IFDEF DELPHI_7}
function TWakaTimeCLIInstaller.RunAndWait(const ACmd: String): AnsiString;
{$ELSE}
function TWakaTimeCLIInstaller.RunAndWait(const ACmd: string): string;
{$ENDIF}
var
  Security: TSecurityAttributes;
  ReadPipe, WritePipe: THandle;
  Start: TStartupInfo;
  ProcessInfo: TProcessInformation;
  Buffer: array[0..4095] of AnsiChar;
  BytesRead: DWORD;
  CmdLine: string;
  StrBuffer: AnsiString;
begin
  TWakaTimeLogger.LogInstall('Creating process: ' + ACmd);
  Result := '';
  ReadPipe := 0;
  WritePipe := 0;

  Security.nLength := SizeOf(TSecurityAttributes);
  Security.bInheritHandle := True;
  Security.lpSecurityDescriptor := nil;

  try
    if CreatePipe(ReadPipe, WritePipe, @Security, 0) then
    begin
      // Prevent the read handle from being inherited by the child process
      SetHandleInformation(ReadPipe, HANDLE_FLAG_INHERIT, 0);

      ZeroMemory(@Start, SizeOf(Start));
      Start.cb := SizeOf(Start);
      Start.dwFlags := STARTF_USESHOWWINDOW or STARTF_USESTDHANDLES;
      Start.wShowWindow := SW_HIDE;
      Start.hStdOutput := WritePipe;
      Start.hStdError := WritePipe;

      CmdLine := ACmd; // Copy command into non-const string
      UniqueString(CmdLine); // CreateProcessW modifies lpCommandLine in-place; ensure it is writable

      if CreateProcess(nil, PChar(CmdLine), @Security, @Security, True,
        CREATE_NO_WINDOW, nil, nil, Start, ProcessInfo) then
      try
        // Close our copy of the write end so ReadFile sees EOF when child exits.
        // Blocking ReadFile drains stdout/stderr continuously (no 4KB pipe deadlock).
        CloseHandle(WritePipe);
        WritePipe := 0;

        repeat
          BytesRead := 0;
          if not ReadFile(ReadPipe, Buffer, SizeOf(Buffer), BytesRead, nil) then
            Break;
          if BytesRead = 0 then
            Break;
          SetString(StrBuffer, PAnsiChar(@Buffer[0]), BytesRead);
          {$IFDEF DELPHI_7}
          Result := Result + StrBuffer;
          {$ELSE}
          Result := Result + String(StrBuffer);
          {$ENDIF}
        until False;

        WaitForSingleObject(ProcessInfo.hProcess, INFINITE);
      finally
        CloseHandle(ProcessInfo.hProcess);
        CloseHandle(ProcessInfo.hThread);
      end;
    end;
  finally
    if ReadPipe <> 0 then
      CloseHandle(ReadPipe);
    if WritePipe <> 0 then
      CloseHandle(WritePipe);
  end;

  Result := Trim(Result);

  TWakaTimeLogger.LogInstall('Create process finished with result: ' + Result);
end;

end.
