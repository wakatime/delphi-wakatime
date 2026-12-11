unit TestWakaTimeSettings;

interface

uses
  TestFramework;

type
  TSettingsTests = class(TTestCase)
  private
    FTempHome: string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure TestResolveWakaTimeHomePath;
    procedure TestCppBuilderDetection;
    procedure TestLoadAndSaveWithWakaTimeHome;
  end;

implementation

uses
  Windows, SysUtils, WakaTimeSettings;

procedure TSettingsTests.SetUp;
begin
  inherited SetUp;
  FTempHome := IncludeTrailingPathDelimiter(GetEnvironmentVariable('TEMP')) + 'wakatime-settings-test-' + IntToStr(GetCurrentProcessId);
  if not DirectoryExists(FTempHome) then
    ForceDirectories(FTempHome);
end;

procedure TSettingsTests.TearDown;
begin
  DeleteFile(FTempHome + '\.wakatime.cfg');
  RemoveDir(FTempHome);
  inherited TearDown;
end;

procedure TSettingsTests.TestResolveWakaTimeHomePath;
begin
  CheckEquals('D:\WakaHome', ResolveWakaTimeHomePath('D:\WakaHome\', 'C:\Users\Diego'));
  CheckEquals('D:\WakaHome', ResolveWakaTimeHomePath('  D:\WakaHome  ', 'C:\Users\Diego'));
  CheckEquals('C:\Users\Diego', ResolveWakaTimeHomePath('', 'C:\Users\Diego'));
  CheckEquals('C:\Users\Diego', ResolveWakaTimeHomePath('   ', 'C:\Users\Diego'));
end;

procedure TSettingsTests.TestCppBuilderDetection;
begin
  CheckTrue(IsCppBuilderFileOrPersonality('', 'C++Builder.Personality.12'));
  CheckTrue(IsCppBuilderFileOrPersonality('C:\src\Main.CPP', ''));
  CheckTrue(IsCppBuilderFileOrPersonality('C:\src\Widget.h', ''));
  CheckFalse(IsCppBuilderFileOrPersonality('C:\src\Unit1.pas', 'Delphi.Personality.12'));
  CheckFalse(IsCppBuilderFileOrPersonality('C:\src\Unit1.fmx', ''));
end;

procedure TSettingsTests.TestLoadAndSaveWithWakaTimeHome;
var
  OldHome: string;
  Settings: TWakaTimeSettings;
begin
  OldHome := GetEnvironmentVariable('WAKATIME_HOME');
  SetEnvironmentVariable('WAKATIME_HOME', PChar(FTempHome));
  try
    Settings := TWakaTimeSettings.Create;
    try
      Settings.Load;
      Settings.ApiKey := 'waka_test_key_123';
      Settings.Debug := True;
      Settings.Save;
    finally
      Settings.Free;
    end;

    Settings := TWakaTimeSettings.Create;
    try
      Settings.Load;
      CheckEquals(FTempHome + '\.wakatime.cfg', Settings.ConfigFilePath);
      CheckEquals(FTempHome + '\.wakatime\', Settings.CLIPath);
      CheckEquals('waka_test_key_123', Settings.ApiKey);
      CheckTrue(Settings.Debug);
    finally
      Settings.Free;
    end;
  finally
    SetEnvironmentVariable('WAKATIME_HOME', PChar(OldHome));
  end;
end;

initialization
  RegisterTest(TSettingsTests.Suite);

end.
