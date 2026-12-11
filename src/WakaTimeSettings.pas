unit WakaTimeSettings;

interface

uses WakaTimeCLIInstaller, WakaTimeCLIInstallerThread;

const
  PluginVersion = '1.6.0';

type
  TWakaTimeSettings = class
  private
    FDebug: Boolean;
    FApiKey: string;
    FPluginLogFileName: string;
    FCLIPath: string;
    FUserProfilePath: string;
    FWakaHomePath: string;
    FConfigFilePath: string;
    FIDEPersonality: string;
    FWakaTimeInstaller: TWakaTimeCLIInstallerThread;
  private
    function GetCLIInstalled: Boolean;
    procedure DetermineIDEPersonality;
  public
    constructor Create;
    destructor Destroy; override;

    procedure EnsureCLIInstalled;
    procedure Load;
    procedure Save;

    property ApiKey: string read FApiKey write FApiKey;
    property Debug: Boolean read FDebug write FDebug;
    property PluginLogFileName: string read FPluginLogFileName;

    property CLIPath: string read FCLIPath;
    property CLIInstalled: Boolean read GetCLIInstalled;
    property IDEPersonality: string read FIDEPersonality;
    property WakaHomePath: string read FWakaHomePath;
    property ConfigFilePath: string read FConfigFilePath;
  end;

function IsCppBuilderFileOrPersonality(const FileName, Personality: string): Boolean;
function ResolveWakaTimeHomePath(const EnvHome, UserProfile: string): string;

function WakaSettings(AutoLoad: Boolean = True): TWakaTimeSettings;

implementation

{$I DelphiVersions.inc}

uses
  ToolsAPI, SysUtils, IniFiles, StrUtils;

var
  _WakaSettings: TWakaTimeSettings = nil;


function WakaSettings(AutoLoad: Boolean): TWakaTimeSettings;
begin
  if _WakaSettings = nil then
   begin
     _WakaSettings := TWakaTimeSettings.Create;
     if AutoLoad then
       _WakaSettings.Load;
   end;

  Result := _WakaSettings;
end;

{ TWakaTimeSettings }

const
  WakaTimeConfigFile = '\.wakatime.cfg';

  {$IFDEF DELPHI_13_0_FLORENCE}
  WakaPluginLogFileName = 'wakatime-d13_0.log';
  {$ENDIF}
  {$IFNDEF DELPHI_13_0_FLORENCE}
  {$IFDEF DELPHI_12_0_ATHENS}
  WakaPluginLogFileName = 'wakatime-d12_0.log';
  {$ENDIF}
  {$ENDIF}
  {$IFDEF DELPHI_11_3_ALEXANDRIA}
  WakaPluginLogFileName = 'wakatime-d11_3.log';
  {$ENDIF}
  {$IFDEF DELPHI_10_4_SYDNEY}
  WakaPluginLogFileName = 'wakatime-d10_4.log';
  {$ENDIF}
  {$IFDEF DELPHI_10_3_RIO}
  WakaPluginLogFileName = 'wakatime-d10_3.log';
  {$ENDIF}
  {$IFDEF DELPHI_10_2_TOKYO}
  WakaPluginLogFileName = 'wakatime-d10_2.log';
  {$ENDIF}
  {$IFDEF DELPHI_10_1_BERLIN}
  WakaPluginLogFileName = 'wakatime-d10_1.log';
  {$ENDIF}
  {$IFDEF DELPHI_10_SEATTLE}
  WakaPluginLogFileName = 'wakatime-d10.log';
  {$ENDIF}
  {$IFDEF DELPHI_XE8}
  WakaPluginLogFileName = 'wakatime-xe8.log';
  {$ENDIF}
  {$IFDEF DELPHI_XE7}
  WakaPluginLogFileName = 'wakatime-xe7.log';
  {$ENDIF}
  {$IFDEF DELPHI_XE6}
  WakaPluginLogFileName = 'wakatime-xe6.log';
  {$ENDIF}
  {$IFDEF DELPHI_XE5}
  WakaPluginLogFileName = 'wakatime-xe5.log';
  {$ENDIF}
  {$IFDEF DELPHI_XE4}
  WakaPluginLogFileName = 'wakatime-xe4.log';
  {$ENDIF}
  {$IFDEF DELPHI_XE3}
  WakaPluginLogFileName = 'wakatime-xe3.log';
  {$ENDIF}
  {$IFDEF DELPHI_XE2}
  WakaPluginLogFileName = 'wakatime-xe2.log';
  {$ENDIF}
  {$IFDEF DELPHI_XE}
  WakaPluginLogFileName = 'wakatime-xe.log';
  {$ENDIF}
  {$IFDEF DELPHI_2010}
  WakaPluginLogFileName = 'wakatime-d2010.log';
  {$ENDIF}
  {$IFDEF DELPHI_2009}
  WakaPluginLogFileName = 'wakatime-d2009.log';
  {$ENDIF}
  {$IFDEF DELPHI_2007_FOR_NET}
  WakaPluginLogFileName = 'wakatime-d2007_net.log';
  {$ENDIF}
  {$IFDEF DELPHI_2007}
  WakaPluginLogFileName = 'wakatime-d2007.log';
  {$ENDIF}
  {$IFDEF DELPHI_2006}
  WakaPluginLogFileName = 'wakatime-d2006.log';
  {$ENDIF}
  {$IFDEF DELPHI_2005}
  WakaPluginLogFileName = 'wakatime-d2005.log';
  {$ENDIF}
  {$IFDEF DELPHI_8_FOR_NET}
  WakaPluginLogFileName = 'wakatime-d8_net.log';
  {$ENDIF}
  {$IFDEF DELPHI_7}
  WakaPluginLogFileName = 'wakatime-d7.log';
  {$ENDIF}
  {$IFDEF DELPHI_6}
  WakaPluginLogFileName = 'wakatime-d6.log';
  {$ENDIF}
  {$IF CompilerVersion < 14.0}
  WakaPluginLogFileName = 'wakatime.log';
  {$IFEND}


function ResolveWakaTimeHomePath(const EnvHome, UserProfile: string): string;
begin
  if Trim(EnvHome) <> '' then
    Result := ExcludeTrailingPathDelimiter(Trim(EnvHome))
  else
    Result := ExcludeTrailingPathDelimiter(UserProfile);
end;

procedure TWakaTimeSettings.EnsureCLIInstalled;
begin
  if not Assigned(FWakaTimeInstaller) then
    FWakaTimeInstaller := TWakaTimeCLIInstallerThread.Create(FCLIPath);
end;

constructor TWakaTimeSettings.Create;
begin
  FUserProfilePath := GetEnvironmentVariable('USERPROFILE');
  FWakaHomePath := ResolveWakaTimeHomePath(GetEnvironmentVariable('WAKATIME_HOME'), FUserProfilePath);
  FConfigFilePath := FWakaHomePath + WakaTimeConfigFile;
  FCLIPath := FWakaHomePath + '\.wakatime\';
  DetermineIDEPersonality;
end;

procedure TWakaTimeSettings.DetermineIDEPersonality;
{$IF CompilerVersion >= 23.0}
var
  PersonalityServices: IOTAPersonalityServices100;
{$IFEND}
begin
  FIDEPersonality := 'delphi';

  {$IF CompilerVersion >= 23.0}
  try
    if Supports(BorlandIDEServices, IOTAPersonalityServices100, PersonalityServices) then
      if IsCppBuilderFileOrPersonality('', PersonalityServices.GetCurrentPersonality) then
        FIDEPersonality := 'cppbuilder';
  except
    // Keep default Delphi personality if the IDE services are not ready yet
  end;
  {$IFEND}
end;

function IsCppBuilderFileOrPersonality(const FileName, Personality: string): Boolean;
const
  CppExtensions: array[0..5] of string = ('.cpp', '.cc', '.cxx', '.h', '.hh', '.hpp');
var
  I: Integer;
begin
  Result := (Pos('c++builder', LowerCase(Personality)) > 0) or
    (Pos('cppbuilder', LowerCase(Personality)) > 0);
  if Result then
    Exit;

  for I := Low(CppExtensions) to High(CppExtensions) do
    if SameText(ExtractFileExt(FileName), CppExtensions[I]) then
    begin
      Result := True;
      Exit;
    end;
end;

destructor TWakaTimeSettings.Destroy;
begin
  FWakaTimeInstaller := nil;
  inherited;
end;

function TWakaTimeSettings.GetCLIInstalled: Boolean;
begin
  Result := FileExists(FCLIPath+'wakatime-cli.exe');
end;

procedure TWakaTimeSettings.Load;
var
  IniFile: TIniFile;
begin
  IniFile := TIniFile.Create(FConfigFilePath);
  try
    FApiKey := IniFile.ReadString('settings', 'api_key', '');
    FDebug  := StrToBool(IniFile.ReadString('settings', 'debug', 'False'));
    FPluginLogFileName := FCLIPath + WakaPluginLogFileName;
  finally
    IniFile.Free;
  end;
end;

procedure TWakaTimeSettings.Save;
var
  IniFile: TIniFile;
begin
  IniFile := TIniFile.Create(FConfigFilePath);
  try
    IniFile.WriteString('settings', 'api_key', FApiKey);
    IniFile.WriteString('settings', 'debug', BoolToStr(FDebug, True));
  finally
    IniFile.Free;
  end;
end;

initialization

finalization
 if Assigned(_WakaSettings) then
  FreeAndNil(_WakaSettings);

end.
