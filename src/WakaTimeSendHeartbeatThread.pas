unit WakaTimeSendHeartbeatThread;

interface

uses
  Classes, SysUtils, ToolsAPI;

type
  TSendHeartbeatThread = class(TThread)
  private
    FCLIPath: string;
    FAPIKey: string;
    FFileName: string;
    FProjectName: string;
    FIsFile: Boolean;
    FTotalLines: Integer;
    FIsWrite: Boolean;
    FPersonality: string;
    FCategory: string;
    FLineNo: Integer;
    FCursorPos: Integer;
    function GetUserAgent: string;
  protected
    procedure Execute; override;
  public
    constructor Create(CLIPath, APIKey, Personality, FileName, ProjectName: string;
      IsFile: Boolean; TotalLines: Integer; IsWrite: Boolean; const Category: string = '';
      LineNo: Integer = 0; CursorPos: Integer = 0);
  end;

implementation

{$I DelphiVersions.inc}

uses
  Windows,
  WakaTimeLogger,
  WakaTimeCommandBuilder,
  WakaTimeSettings;

const
  {$IFDEF DELPHI_13_0_FLORENCE}
  DelphiVersion = '13.0';
  {$ENDIF}
  {$IFNDEF DELPHI_13_0_FLORENCE}
  {$IFDEF DELPHI_12_0_ATHENS}
  DelphiVersion = '12.0';
  {$ENDIF}
  {$ENDIF}
  {$IFDEF DELPHI_11_3_ALEXANDRIA}
  DelphiVersion = '11.3';
  {$ENDIF}
  {$IFDEF DELPHI_10_4_SYDNEY}
  DelphiVersion = '10.4';
  {$ENDIF}
  {$IFDEF DELPHI_10_3_RIO}
  DelphiVersion = '10.3';
  {$ENDIF}
  {$IFDEF DELPHI_10_2_TOKYO}
  DelphiVersion = '10.2';
  {$ENDIF}
  {$IFDEF DELPHI_10_1_BERLIN}
  DelphiVersion = '10.1';
  {$ENDIF}
  {$IFDEF DELPHI_10_SEATTLE}
  DelphiVersion = '10.0';
  {$ENDIF}
  {$IFDEF DELPHI_XE8}
  DelphiVersion = 'XE8';
  {$ENDIF}
  {$IFDEF DELPHI_XE7}
  DelphiVersion = 'XE7';
  {$ENDIF}
  {$IFDEF DELPHI_XE6}
  DelphiVersion = 'XE6';
  {$ENDIF}
  {$IFDEF DELPHI_XE5}
  DelphiVersion = 'XE5';
  {$ENDIF}
  {$IFDEF DELPHI_XE4}
  DelphiVersion = 'XE4';
  {$ENDIF}
  {$IFDEF DELPHI_XE3}
  DelphiVersion = 'XE3';
  {$ENDIF}
  {$IFDEF DELPHI_XE2}
  DelphiVersion = 'XE2';
  {$ENDIF}
  {$IFDEF DELPHI_XE}
  DelphiVersion = 'XE';
  {$ENDIF}
  {$IFDEF DELPHI_2010}
  DelphiVersion = '2010';
  {$ENDIF}
  {$IFDEF DELPHI_2009}
  DelphiVersion = '2009';
  {$ENDIF}
  {$IFDEF DELPHI_2007_FOR_NET}
  DelphiVersion = '2007.NET';
  {$ENDIF}
  {$IFDEF DELPHI_2007}
  DelphiVersion = '2007';
  {$ENDIF}
  {$IFDEF DELPHI_2006}
  DelphiVersion = '2006';
  {$ENDIF}
  {$IFDEF DELPHI_2005}
  DelphiVersion = '2005';
  {$ENDIF}
  {$IFDEF DELPHI_8_FOR_NET}
  DelphiVersion = '8.NET';
  {$ENDIF}
  {$IFDEF DELPHI_7}
  DelphiVersion = '7.0';
  {$ENDIF}
  {$IFDEF DELPHI_6}
  DelphiVersion = '6.0';
  {$ENDIF}
  {$IF CompilerVersion < 14.0}
  DelphiVersion = 'unknown';
  {$IFEND}

constructor TSendHeartbeatThread.Create(CLIPath, APIKey, Personality, FileName,
  ProjectName: string; IsFile: Boolean; TotalLines: Integer; IsWrite: Boolean;
  const Category: string = ''; LineNo: Integer = 0; CursorPos: Integer = 0);
begin
  inherited Create(False);
  FreeOnTerminate := True;
  FCLIPath := CLIPath;
  FAPIKey := APIKey;
  FFileName := FileName;
  FProjectName := ChangeFileExt(ProjectName, '');
  FPersonality := Personality;
  FIsFile := IsFile;
  FTotalLines := TotalLines;
  FIsWrite := IsWrite;
  FCategory := Category;
  FLineNo := LineNo;
  FCursorPos := CursorPos;
end;

function TSendHeartbeatThread.GetUserAgent: string;
begin
  Result := BuildPluginUserAgent(DelphiVersion, PluginVersion, FPersonality);
end;

procedure TSendHeartbeatThread.Execute;
var
  CommandLine, CLIFileName: string;
  StartInfo: TStartupInfo;
  ProcessInfo: TProcessInformation;
begin
  if (FAPIKey = '') then
  begin
    TWakaTimeLogger.Log('ApiKey not found =(');
    exit;
  end;

  CLIFileName := IncludeTrailingPathDelimiter(FCLIPath) + 'wakatime-cli.exe';
  CommandLine := QuoteWindowsArg(CLIFileName) + ' ' +
    BuildHeartbeatCommandLine(FFileName, FProjectName, GetUserAgent, FTotalLines, FIsWrite,
      FCategory, FLineNo, FCursorPos);
  UniqueString(CommandLine); // CreateProcessW modifies lpCommandLine in-place

  TWakaTimeLogger.Log('Running: ' + CLIFileName);
  TWakaTimeLogger.Log('With commands: ' + CommandLine);
  try
    FillChar(StartInfo, SizeOf(StartInfo), #0);
    StartInfo.cb := SizeOf(StartInfo);
    StartInfo.dwFlags := STARTF_USESHOWWINDOW;
    StartInfo.wShowWindow := SW_HIDE;

    if not CreateProcess(nil, PChar(CommandLine), nil, nil, False,
      CREATE_NO_WINDOW, nil, nil, StartInfo, ProcessInfo) then
      TWakaTimeLogger.Log('Failed to launch wakatime-cli (error ' +
        IntToStr(GetLastError) + ').')
    else
    begin
      CloseHandle(ProcessInfo.hProcess);
      CloseHandle(ProcessInfo.hThread);
      TWakaTimeLogger.Log('Command executed.');
    end;
  except
    on E: Exception do
      TWakaTimeLogger.Log('Error sending command to wakatime-cli => ' + E.Message);
  end;
end;

end.
