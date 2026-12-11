unit TestWakaTimeCLIInstaller;

interface

uses
  TestFramework;

type
  TCLInstallerTests = class(TTestCase)
  private
    FTempDir: string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestDetectWindowsArchitecture;
    procedure TestRunAndWaitHandlesLargeOutputWithoutDeadlock;
    procedure TestUnzipFileOverwritesExistingExecutable;
  end;

implementation

uses
  Windows, SysUtils, Classes, WakaTimeCLIInstaller;

procedure TCLInstallerTests.SetUp;
var
  LongTemp: array[0..MAX_PATH] of Char;
  TempEnv: string;
begin
  inherited SetUp;
  TempEnv := GetEnvironmentVariable('TEMP');
  if GetLongPathName(PChar(TempEnv), LongTemp, SizeOf(LongTemp)) > 0 then
    TempEnv := LongTemp;
  FTempDir := IncludeTrailingPathDelimiter(TempEnv) + 'wakatime-cli-test-' + IntToStr(GetCurrentProcessId);
  if not DirectoryExists(FTempDir) then
    ForceDirectories(FTempDir);
end;

procedure TCLInstallerTests.TearDown;
var
  SearchRec: TSearchRec;
begin
  if FindFirst(FTempDir + '\*.*', faAnyFile, SearchRec) = 0 then
  try
    repeat
      DeleteFile(FTempDir + '\' + SearchRec.Name);
    until FindNext(SearchRec) <> 0;
  finally
    FindClose(SearchRec);
  end;
  RemoveDir(FTempDir);
  inherited TearDown;
end;

procedure TCLInstallerTests.TestDetectWindowsArchitecture;
begin
  // Test host is x64 Windows; even a 32-bit test process must detect amd64
  CheckEquals('amd64', DetectWindowsArchitecture);
end;

procedure TCLInstallerTests.TestRunAndWaitHandlesLargeOutputWithoutDeadlock;
var
  Installer: TWakaTimeCLIInstaller;
  Output: string;
begin
  Installer := TWakaTimeCLIInstaller.Create(FTempDir);
  try
    // Output ~12KB to stdout, which exceeds the default 4KB Windows pipe buffer
    Output := Installer.RunAndWait('powershell.exe -noprofile -command "Write-Output (''x'' * 12000)"');
    CheckTrue(Length(Output) >= 12000, 'Expected at least 12000 chars, got ' + IntToStr(Length(Output)));
  finally
    Installer.Free;
  end;
end;

procedure TCLInstallerTests.TestUnzipFileOverwritesExistingExecutable;
var
  Installer: TWakaTimeCLIInstaller;
  PayloadDir, ZipFile, Content: string;
  Lines: TStringList;
begin
  Lines := TStringList.Create;
  try
    // Simulate an existing old CLI binary
    ForceDirectories(FTempDir + '\.wakatime');
    Lines.Text := 'old-binary';
    Lines.SaveToFile(FTempDir + '\.wakatime\wakatime-cli.exe');

    // Create a fake release zip containing a new CLI binary
    PayloadDir := FTempDir + '\payload';
    ForceDirectories(PayloadDir);
    Lines.Text := 'new-binary-v2.28.4';
    Lines.SaveToFile(PayloadDir + '\wakatime-cli-windows-amd64.exe');

    ZipFile := FTempDir + '\wakatime-cli.zip';
    Installer := TWakaTimeCLIInstaller.Create(FTempDir + '\.wakatime');
    try
      Installer.RunAndWait('powershell.exe -noprofile -command "Compress-Archive -Path ''' + PayloadDir + '\*'' -DestinationPath ''' + ZipFile + '''"');
      CheckTrue(FileExists(ZipFile), 'Test zip should be created');

      Installer.UnzipFile(ZipFile, FTempDir + '\.wakatime');

      Lines.LoadFromFile(FTempDir + '\.wakatime\wakatime-cli.exe');
      Content := Trim(Lines.Text);
      CheckEquals('new-binary-v2.28.4', Content);
      CheckFalse(FileExists(FTempDir + '\.wakatime\wakatime-cli.exe.backup'), 'Backup should be removed after successful update');
    finally
      Installer.Free;
    end;
  finally
    Lines.Free;
  end;
end;

initialization
  RegisterTest(TCLInstallerTests.Suite);

end.
